#!/usr/bin/env python3
# =============================================================================
# YOLO Inference Node
# =============================================================================
# アクセラレータ抽象化レイヤーを使用したYOLO推論ノード
# 対応: NPU (RK3588), CUDA (Jetson), CPU
# =============================================================================

import os
import time
import numpy as np
import cv2
import rclpy
from rclpy.node import Node
from sensor_msgs.msg import Image
from vision_msgs.msg import Detection2DArray, Detection2D, ObjectHypothesisWithPose
from cv_bridge import CvBridge


class InferenceBackend:
    """推論バックエンド抽象基底クラス"""
    
    def __init__(self, model_path: str, **kwargs):
        self.model_path = model_path
        self.input_size = kwargs.get('input_size', (640, 640))
        self.confidence_threshold = kwargs.get('confidence_threshold', 0.5)
        self.nms_threshold = kwargs.get('nms_threshold', 0.4)
    
    def preprocess(self, image: np.ndarray) -> np.ndarray:
        """前処理"""
        resized = cv2.resize(image, self.input_size)
        normalized = resized.astype(np.float32) / 255.0
        # HWC -> CHW -> NCHW
        transposed = np.transpose(normalized, (2, 0, 1))
        batched = np.expand_dims(transposed, axis=0)
        return batched
    
    def postprocess(self, outputs, original_shape) -> list:
        """後処理 - YOLOv8形式の出力をパース"""
        # 出力形式: [batch, num_classes + 4, num_detections]
        # 実装はモデル形式に依存
        return []
    
    def infer(self, image: np.ndarray) -> list:
        """推論実行（サブクラスで実装）"""
        raise NotImplementedError


class ONNXBackend(InferenceBackend):
    """ONNX Runtime バックエンド (CPU/GPU)"""
    
    def __init__(self, model_path: str, **kwargs):
        super().__init__(model_path, **kwargs)
        import onnxruntime as ort
        
        providers = ['CPUExecutionProvider']
        
        # CUDAが利用可能な場合
        if 'CUDAExecutionProvider' in ort.get_available_providers():
            providers.insert(0, 'CUDAExecutionProvider')
            print("Using CUDA execution provider")
        
        self.session = ort.InferenceSession(model_path, providers=providers)
        self.input_name = self.session.get_inputs()[0].name
        print(f"ONNX model loaded: {model_path}")
    
    def infer(self, image: np.ndarray) -> list:
        input_tensor = self.preprocess(image)
        outputs = self.session.run(None, {self.input_name: input_tensor})
        return self.postprocess(outputs, image.shape[:2])


class RKNNBackend(InferenceBackend):
    """RKNN バックエンド (RK3588 NPU)"""
    
    def __init__(self, model_path: str, **kwargs):
        super().__init__(model_path, **kwargs)
        
        try:
            from rknnlite.api import RKNNLite
            
            self.rknn = RKNNLite()
            
            # RKNNモデルの読み込み
            if model_path.endswith('.rknn'):
                ret = self.rknn.load_rknn(model_path)
            else:
                print(f"Warning: Expected .rknn model, got {model_path}")
                ret = -1
            
            if ret != 0:
                raise RuntimeError(f"Failed to load RKNN model: {model_path}")
            
            # NPUで初期化
            ret = self.rknn.init_runtime(core_mask=RKNNLite.NPU_CORE_0_1_2)
            if ret != 0:
                raise RuntimeError("Failed to init RKNN runtime")
            
            print(f"RKNN model loaded on NPU: {model_path}")
            
        except ImportError:
            raise RuntimeError("RKNN Lite is not available")
    
    def preprocess(self, image: np.ndarray) -> np.ndarray:
        """RKNN用前処理 (正規化はモデル内で実行)"""
        resized = cv2.resize(image, self.input_size)
        return resized
    
    def infer(self, image: np.ndarray) -> list:
        input_tensor = self.preprocess(image)
        outputs = self.rknn.inference(inputs=[input_tensor])
        return self.postprocess(outputs, image.shape[:2])


class YOLOInferenceNode(Node):
    """YOLO推論ROS2ノード"""
    
    def __init__(self):
        super().__init__('yolo_inference_node')
        
        # パラメータ宣言
        self.declare_parameter('accelerator', os.environ.get('ACCELERATOR', 'cpu'))
        self.declare_parameter('model_path', os.environ.get('MODEL_PATH', '/opt/models/yolov8n.onnx'))
        self.declare_parameter('confidence_threshold', float(os.environ.get('CONFIDENCE_THRESHOLD', '0.5')))
        self.declare_parameter('input_topic', os.environ.get('INPUT_TOPIC', '/camera/image_raw'))
        self.declare_parameter('output_topic', os.environ.get('OUTPUT_TOPIC', '/detection/result'))
        
        # パラメータ取得
        accelerator = self.get_parameter('accelerator').value
        model_path = self.get_parameter('model_path').value
        confidence = self.get_parameter('confidence_threshold').value
        input_topic = self.get_parameter('input_topic').value
        output_topic = self.get_parameter('output_topic').value
        
        self.get_logger().info(f"Initializing with accelerator: {accelerator}")
        self.get_logger().info(f"Model path: {model_path}")
        
        # 推論バックエンドの初期化
        self.backend = self._create_backend(
            accelerator, 
            model_path, 
            confidence_threshold=confidence
        )
        
        # CV Bridge
        self.bridge = CvBridge()
        
        # Publisher/Subscriber
        self.detection_pub = self.create_publisher(
            Detection2DArray, 
            output_topic, 
            10
        )
        
        self.image_sub = self.create_subscription(
            Image,
            input_topic,
            self.image_callback,
            10
        )
        
        # 統計
        self.frame_count = 0
        self.total_inference_time = 0.0
        
        self.get_logger().info("YOLO Inference Node initialized")
    
    def _create_backend(self, accelerator: str, model_path: str, **kwargs) -> InferenceBackend:
        """アクセラレータに応じたバックエンドを作成"""
        
        if accelerator == 'npu':
            try:
                return RKNNBackend(model_path, **kwargs)
            except Exception as e:
                self.get_logger().warn(f"NPU backend failed: {e}, falling back to CPU")
                accelerator = 'cpu'
        
        if accelerator in ['cuda', 'gpu']:
            # CUDA対応はONNXBackendが自動検出
            pass
        
        # デフォルト: ONNX Runtime
        return ONNXBackend(model_path, **kwargs)
    
    def image_callback(self, msg: Image):
        """画像コールバック"""
        try:
            # ROS Image -> OpenCV
            cv_image = self.bridge.imgmsg_to_cv2(msg, desired_encoding='bgr8')
            
            # 推論実行
            start_time = time.time()
            detections = self.backend.infer(cv_image)
            inference_time = time.time() - start_time
            
            # 統計更新
            self.frame_count += 1
            self.total_inference_time += inference_time
            
            if self.frame_count % 100 == 0:
                avg_time = self.total_inference_time / self.frame_count
                fps = 1.0 / avg_time if avg_time > 0 else 0
                self.get_logger().info(
                    f"Avg inference time: {avg_time*1000:.2f}ms ({fps:.1f} FPS)"
                )
            
            # 検出結果をパブリッシュ
            detection_msg = self._create_detection_msg(detections, msg.header)
            self.detection_pub.publish(detection_msg)
            
        except Exception as e:
            self.get_logger().error(f"Inference error: {e}")
    
    def _create_detection_msg(self, detections: list, header) -> Detection2DArray:
        """検出結果をROS2メッセージに変換"""
        msg = Detection2DArray()
        msg.header = header
        
        for det in detections:
            detection = Detection2D()
            detection.header = header
            
            # バウンディングボックス
            detection.bbox.center.position.x = det['x']
            detection.bbox.center.position.y = det['y']
            detection.bbox.size_x = det['width']
            detection.bbox.size_y = det['height']
            
            # クラスと信頼度
            hypothesis = ObjectHypothesisWithPose()
            hypothesis.hypothesis.class_id = str(det['class_id'])
            hypothesis.hypothesis.score = det['confidence']
            detection.results.append(hypothesis)
            
            msg.detections.append(detection)
        
        return msg


def main(args=None):
    rclpy.init(args=args)
    
    node = YOLOInferenceNode()
    
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == '__main__':
    main()
