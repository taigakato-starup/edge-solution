cmake_minimum_required(VERSION 3.8)
project(edge_ai_interfaces)

if(CMAKE_COMPILER_IS_GNUCXX OR CMAKE_CXX_COMPILER_ID MATCHES "Clang")
  add_compile_options(-Wall -Wextra -Wpedantic)
endif()

find_package(ament_cmake REQUIRED)
find_package(rosidl_default_generators REQUIRED)
find_package(std_msgs REQUIRED)
find_package(sensor_msgs REQUIRED)
find_package(geometry_msgs REQUIRED)

# メッセージ・サービス定義
rosidl_generate_interfaces(${PROJECT_NAME}
  "msg/Detection.msg"
  "msg/InferenceResult.msg"
  "msg/ModelInfo.msg"
  "srv/LoadModel.srv"
  "srv/GetModelInfo.srv"
  DEPENDENCIES std_msgs sensor_msgs geometry_msgs
)

ament_export_dependencies(rosidl_default_runtime)

ament_package()
