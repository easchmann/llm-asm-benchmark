    .section .rodata
    .align 32
.Lone_third_ymm:
    .quad 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555
    .align 8
.Lone_third:
    .quad 0x3FD5555555555555

    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .size jacobi1d, .-jacobi1d

jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    leaq    -2(%r13), %rbx      # rbx = n - 2 (number of interior points)

    vmovupd .Lone_third_ymm(%rip), %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3]

.Louter_loop:
    # ===== Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 =====
    movq    %rbx, %r10
    shrq    $2, %r10            # r10 = vec_count = (n-2) / 4
    movq    %rbx, %r11
    andq    $3, %r11            # r11 = rem = (n-2) % 4

    leaq    0(%r14), %rdi       # rdi -> A[0] (i.e., A[i-1] for i=1)
    leaq    8(%r15), %rsi       # rsi -> B[1] (i.e., B[i] for i=1)

    testq   %r10, %r10
    jz      .Lpass1_vec_done

.Lpass1_vec_loop:
    vmovupd (%rdi), %ymm1       # A[i-1 .. i+2]
    vmovupd 8(%rdi), %ymm2      # A[i   .. i+3]
    vmovupd 16(%rdi), %ymm3     # A[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %r10
    jnz     .Lpass1_vec_loop
.Lpass1_vec_done:

    testq   %r11, %r11
    jz      .Lpass1_done

.Lpass1_scalar_loop:
    movsd   (%rdi), %xmm1       # A[i-1]
    movsd   8(%rdi), %xmm2      # A[i]
    addsd   %xmm2, %xmm1
    movsd   16(%rdi), %xmm2     # A[i+1]
    addsd   %xmm2, %xmm1
    mulsd   .Lone_third(%rip), %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r11
    jnz     .Lpass1_scalar_loop
.Lpass1_done:

    # ===== Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 =====
    movq    %rbx, %r10
    shrq    $2, %r10
    movq    %rbx, %r11
    andq    $3, %r11

    leaq    0(%r15), %rdi       # rdi -> B[0] (i.e., B[i-1] for i=1)
    leaq    8(%r14), %rsi       # rsi -> A[1] (i.e., A[i] for i=1)

    testq   %r10, %r10
    jz      .Lpass2_vec_done

.Lpass2_vec_loop:
    vmovupd (%rdi), %ymm1       # B[i-1 .. i+2]
    vmovupd 8(%rdi), %ymm2      # B[i   .. i+3]
    vmovupd 16(%rdi), %ymm3     # B[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %r10
    jnz     .Lpass2_vec_loop
.Lpass2_vec_done:

    testq   %r11, %r11
    jz      .Lpass2_done

.Lpass2_scalar_loop:
    movsd   (%rdi), %xmm1       # B[i-1]
    movsd   8(%rdi), %xmm2      # B[i]
    addsd   %xmm2, %xmm1
    movsd   16(%rdi), %xmm2     # B[i+1]
    addsd   %xmm2, %xmm1
    mulsd   .Lone_third(%rip), %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r11
    jnz     .Lpass2_scalar_loop
.Lpass2_done:

    decq    %r12
    jnz     .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
