#!/usr/bin/env python3
# =============================================================================
# AI Inference ROS2 Node
# =============================================================================
# YOLOベースの物体検出ROS2ノード
# アクセラレータ抽象化対応: NPU (RK3588), CUDA (Jetson), CPU
# =============================================================================

import os
import sys
import time
import numpy as np
import cv2

import rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy, HistoryPolicy
from sensor_msgs.msg import Image
from vision_msgs.msg import Detection2DArray, Detection2D, ObjectHypothesisWithPose
from cv_bridge import CvBridge

# COCO クラス名
COCO_CLASSES = [
    "person", "bicycle", "car", "motorcycle", "airplane", "bus", "train", "truck",
    "boat", "traffic light", "fire hydrant", "stop sign", "parking meter", "bench",
    "bird", "cat", "dog", "horse", "sheep", "cow", "elephant", "bear", "zebra",
    "giraffe", "backpack", "umbrella", "handbag", "tie", "suitcase", "frisbee",
    "skis", "snowboard", "sports ball", "kite", "baseball bat", "baseball glove",
    "skateboard", "surfboard", "tennis racket", "bottle", "wine glass", "cup",
    "fork", "knife", "spoon", "bowl", "banana", "apple", "sandwich", "orange",
    "broccoli", "carrot", "hot dog", "pizza", "donut", "cake", "chair", "couch",
    "potted plant", "bed", "dining table", "toilet", "tv", "laptop", "mouse",
    "remote", "keyboard", "cell phone", "microwave", "oven", "toaster", "sink",
    "refrigerator", "book", "clock", "vase", "scissors", "teddy bear", "hair drier",
    "toothbrush"
]


class AIInferenceNode(Node):
    """AI推論ノード"""
    
    def __init__(self):
        super().__init__('ai_inference')
        
        # パラメータ宣言
        self.declare_parameter('accelerator', 'cpu')
        self.declare_parameter('model_path', '/opt/models/yolov8n.onnx')
        self.declare_parameter('confidence_threshold', 0.5)
        self.declare_parameter('nms_threshold', 0.4)
        self.declare_parameter('input_topic', '/camera/image_raw')
        self.declare_parameter('output_topic', '/detection/result')
        
        # パラメータ取得
        self.accelerator = self.get_parameter('accelerator').value
        self.model_path = self.get_parameter('model_path').value
        self.confidence_threshold = self.get_parameter('confidence_threshold').value
        self.nms_threshold = self.get_parameter('nms_threshold').value
        input_topic = self.get_parameter('input_topic').value
        output_topic = self.get_parameter('output_topic').value
        
        self.get_logger().info(f"Accelerator: {self.accelerator}")
        self.get_logger().info(f"Model: {self.model_path}")
        
        # CV Bridge
        self.bridge = CvBridge()
        
        # 推論エンジンの初期化
        self.model = None
        self._init_inference_engine()
        
        # QoS設定
        qos = QoSProfile(
            reliability=ReliabilityPolicy.BEST_EFFORT,
            history=HistoryPolicy.KEEP_LAST,
            depth=1
        )
        
        # Subscriber
        self.image_sub = self.create_subscription(
            Image,
            input_topic,
            self.image_callback,
            qos
        )
        
        # Publisher
        self.detection_pub = self.create_publisher(
            Detection2DArray,
            output_topic,
            10
        )
        
        # 統計
        self.frame_count = 0
        self.total_time = 0.0
        
        self.get_logger().info("AI Inference Node initialized")
    
    def _init_inference_engine(self):
        """推論エンジンの初期化"""
        if not os.path.exists(self.model_path):
            self.get_logger().error(f"Model not found: {self.model_path}")
            return
        
        if self.accelerator == 'npu':
            self._init_rknn()
        elif self.accelerator == 'cuda':
            self._init_tensorrt()
        else:
            self._init_onnx()
    
    def _init_rknn(self):
        """RKNN (NPU) バックエンドの初期化"""
        try:
            from rknnlite.api import RKNNLite
            
            self.rknn = RKNNLite()
            
            # .rknnモデルを期待
            rknn_path = self.model_path.replace('.onnx', '.rknn')
            if os.path.exists(rknn_path):
                self.model_path = rknn_path
            
            ret = self.rknn.load_rknn(self.model_path)
            if ret != 0:
                raise RuntimeError(f"Load RKNN model failed: {ret}")
            
            ret = self.rknn.init_runtime(core_mask=RKNNLite.NPU_CORE_0_1_2)
            if ret != 0:
                raise RuntimeError(f"Init RKNN runtime failed: {ret}")
            
            self.model = self.rknn
            self.get_logger().info("RKNN NPU backend initialized")
            
        except Exception as e:
            self.get_logger().warn(f"RKNN init failed: {e}, falling back to ONNX")
            self._init_onnx()
    
    def _init_tensorrt(self):
        """TensorRT バックエンドの初期化"""
        try:
            # TensorRTエンジンファイルを確認
            trt_path = self.model_path.replace('.onnx', '.engine')
            if os.path.exists(trt_path):
                self.model_path = trt_path
            
            # TensorRT初期化（実装は省略、ultralytics等を使用）
            from ultralytics import YOLO
            self.model = YOLO(self.model_path)
            self.get_logger().info("TensorRT/CUDA backend initialized")
            
        except Exception as e:
            self.get_logger().warn(f"TensorRT init failed: {e}, falling back to ONNX")
            self._init_onnx()
    
    def _init_onnx(self):
        """ONNX Runtime バックエンドの初期化"""
        try:
            import onnxruntime as ort
            
            providers = ['CPUExecutionProvider']
            if 'CUDAExecutionProvider' in ort.get_available_providers():
                providers.insert(0, 'CUDAExecutionProvider')
            
            self.session = ort.InferenceSession(self.model_path, providers=providers)
            self.input_name = self.session.get_inputs()[0].name
            self.input_shape = self.session.get_inputs()[0].shape
            
            self.model = self.session
            self.get_logger().info(f"ONNX Runtime backend initialized: {providers[0]}")
            
        except Exception as e:
            self.get_logger().error(f"ONNX init failed: {e}")
    
    def image_callback(self, msg: Image):
        """画像コールバック"""
        if self.model is None:
            return
        
        try:
            # 画像変換
            cv_image = self.bridge.imgmsg_to_cv2(msg, 'bgr8')
            
            # 推論
            start = time.time()
            detections = self._inference(cv_image)
            elapsed = time.time() - start
            
            # 統計
            self.frame_count += 1
            self.total_time += elapsed
            
            if self.frame_count % 30 == 0:
                avg = self.total_time / self.frame_count * 1000
                fps = 1000 / avg if avg > 0 else 0
                self.get_logger().info(f"Avg: {avg:.1f}ms, FPS: {fps:.1f}")
            
            # パブリッシュ
            det_msg = self._create_msg(detections, msg.header, cv_image.shape)
            self.detection_pub.publish(det_msg)
            
        except Exception as e:
            self.get_logger().error(f"Inference error: {e}")
    
    def _inference(self, image: np.ndarray) -> list:
        """推論実行"""
        # 前処理
        input_size = (640, 640)
        resized = cv2.resize(image, input_size)
        normalized = resized.astype(np.float32) / 255.0
        transposed = np.transpose(normalized, (2, 0, 1))
        batched = np.expand_dims(transposed, axis=0)
        
        # 推論
        if hasattr(self, 'rknn'):
            # RKNN
            outputs = self.rknn.inference(inputs=[resized])
        else:
            # ONNX
            outputs = self.session.run(None, {self.input_name: batched})
        
        # 後処理
        return self._postprocess(outputs, image.shape[:2], input_size)
    
    def _postprocess(self, outputs, orig_shape, input_size) -> list:
        """YOLOv8出力の後処理"""
        detections = []
        
        # YOLOv8出力: [1, 84, 8400] (4 box + 80 classes)
        output = outputs[0]
        if len(output.shape) == 3:
            output = output[0]  # バッチ次元除去
        
        # Transpose if needed: [84, 8400] -> [8400, 84]
        if output.shape[0] < output.shape[1]:
            output = output.T
        
        h_orig, w_orig = orig_shape
        h_input, w_input = input_size
        
        for row in output:
            # row: [x, y, w, h, class_scores...]
            x, y, w, h = row[:4]
            scores = row[4:]
            
            class_id = np.argmax(scores)
            confidence = scores[class_id]
            
            if confidence < self.confidence_threshold:
                continue
            
            # 座標をオリジナルサイズにスケール
            x1 = int((x - w/2) * w_orig / w_input)
            y1 = int((y - h/2) * h_orig / h_input)
            x2 = int((x + w/2) * w_orig / w_input)
            y2 = int((y + h/2) * h_orig / h_input)
            
            detections.append({
                'class_id': int(class_id),
                'class_name': COCO_CLASSES[class_id] if class_id < len(COCO_CLASSES) else str(class_id),
                'confidence': float(confidence),
                'bbox': [x1, y1, x2, y2]
            })
        
        return detections
    
    def _create_msg(self, detections: list, header, shape) -> Detection2DArray:
        """ROS2メッセージ作成"""
        msg = Detection2DArray()
        msg.header = header
        
        for det in detections:
            d = Detection2D()
            d.header = header
            
            x1, y1, x2, y2 = det['bbox']
            d.bbox.center.position.x = float((x1 + x2) / 2)
            d.bbox.center.position.y = float((y1 + y2) / 2)
            d.bbox.size_x = float(x2 - x1)
            d.bbox.size_y = float(y2 - y1)
            
            hyp = ObjectHypothesisWithPose()
            hyp.hypothesis.class_id = det['class_name']
            hyp.hypothesis.score = det['confidence']
            d.results.append(hyp)
            
            msg.detections.append(d)
        
        return msg


def main(args=None):
    rclpy.init(args=args)
    node = AIInferenceNode()
    
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == '__main__':
    main()
