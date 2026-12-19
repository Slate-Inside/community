cmake_minimum_required(VERSION 3.16)
project(slate-community-window LANGUAGES CXX)

find_package(Qt6 6.8 REQUIRED COMPONENTS DBus Qml Widgets WebEngineQuick)
set(CMAKE_AUTOMOC ON)
add_executable(slate-community-window main.cpp)
target_compile_features(slate-community-window PRIVATE cxx_std_17)
target_link_libraries(slate-community-window PRIVATE
    Qt6::DBus Qt6::Qml Qt6::Widgets Qt6::WebEngineQuick)
install(TARGETS slate-community-window RUNTIME DESTINATION bin)
