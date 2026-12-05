cmake_minimum_required(VERSION 3.22)
project(PrataInstaller VERSION 0.1.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Quick QuickControls2 DBus)
qt_standard_project_setup(REQUIRES 6.8)
add_subdirectory(Prata/Installer)

include(CTest)
if(BUILD_TESTING)
    find_package(Qt6 REQUIRED COMPONENTS QuickTest Test)
    add_executable(prata-installer-tests tests/main.cpp)
    target_link_libraries(prata-installer-tests PRIVATE Qt6::QuickTest Qt6::QuickControls2)
    add_test(NAME prata-installer-visual
        COMMAND prata-installer-tests -input "${CMAKE_CURRENT_SOURCE_DIR}/tests")

    find_program(DBUS_RUN_SESSION dbus-run-session)
    if(DBUS_RUN_SESSION)
        add_executable(prata-inventory-tests tests/inventory.cpp
            Prata/Installer/inventoryclient.cpp Prata/Installer/inventoryclient.h)
        target_include_directories(prata-inventory-tests PRIVATE Prata/Installer)
        target_compile_definitions(prata-inventory-tests PRIVATE
            PRATA_PREPARE_FIXTURE="${CMAKE_CURRENT_SOURCE_DIR}/tests/prepare_fixture.py")
        target_link_libraries(prata-inventory-tests PRIVATE Qt6::DBus Qt6::Test)
        add_test(NAME prata-installer-inventory
            COMMAND "${DBUS_RUN_SESSION}" "$<TARGET_FILE:prata-inventory-tests>")
    endif()
endif()
