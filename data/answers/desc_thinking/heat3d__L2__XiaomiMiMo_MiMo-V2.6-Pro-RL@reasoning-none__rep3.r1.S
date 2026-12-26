    .section .rodata
    .align 8
    .Lc025:    .double 0.25
    .Lc125:    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Format: void heat3d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rsi, %rax
    imulq   $24, %rax           # rax = 24n
    vpbroadcastq %rax, %ymm28   # ymm28 = [24n * 8] in byte offsets for row/chan
    vpbroadcastq %rsi, %ymm27   # ymm27 = [n] (element counts)

    # Emission schedule for vector body (vector count 1 <== 4 <== 16 <== 18)
    # 18 vertical micro-kernels per k-step (1, 2, 8, 8, 8 <= 8, 8, 3, 4, 9 => 18*4 = 8+8+4 = 18)


    .Ldone:
    ret
    .size heat3d, .-heat3d
