#!/usr/bin/env python3
# =============================================================================
# AI Inference Launch File
# =============================================================================

import os
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.substitutions import LaunchConfiguration, EnvironmentVariable
from launch_ros.actions import Node


def generate_launch_description():
    # Launch引数の定義
    accelerator_arg = DeclareLaunchArgument(
        'accelerator',
        default_value=EnvironmentVariable('ACCELERATOR', default_value='cpu'),
        description='Inference accelerator: npu, cuda, cpu'
    )
    
    model_path_arg = DeclareLaunchArgument(
        'model_path',
        default_value=EnvironmentVariable('MODEL_PATH', default_value='/opt/models/yolov8n.onnx'),
        description='Path to the model file'
    )
    
    confidence_arg = DeclareLaunchArgument(
        'confidence_threshold',
        default_value=EnvironmentVariable('CONFIDENCE_THRESHOLD', default_value='0.5'),
        description='Detection confidence threshold'
    )
    
    input_topic_arg = DeclareLaunchArgument(
        'input_topic',
        default_value=EnvironmentVariable('INPUT_TOPIC', default_value='/camera/image_raw'),
        description='Input image topic'
    )
    
    output_topic_arg = DeclareLaunchArgument(
        'output_topic',
        default_value=EnvironmentVariable('OUTPUT_TOPIC', default_value='/detection/result'),
        description='Output detection topic'
    )
    
    # AI推論ノード
    ai_inference_node = Node(
        package='edge_ai_nodes',
        executable='ai_inference_node.py',
        name='ai_inference',
        output='screen',
        parameters=[{
            'accelerator': LaunchConfiguration('accelerator'),
            'model_path': LaunchConfiguration('model_path'),
            'confidence_threshold': LaunchConfiguration('confidence_threshold'),
            'input_topic': LaunchConfiguration('input_topic'),
            'output_topic': LaunchConfiguration('output_topic'),
        }],
        remappings=[
            ('image', LaunchConfiguration('input_topic')),
            ('detections', LaunchConfiguration('output_topic')),
        ]
    )
    
    return LaunchDescription([
        accelerator_arg,
        model_path_arg,
        confidence_arg,
        input_topic_arg,
        output_topic_arg,
        ai_inference_node,
    ])
