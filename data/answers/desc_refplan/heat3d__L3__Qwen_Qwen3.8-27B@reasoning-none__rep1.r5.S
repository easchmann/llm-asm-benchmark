    .section .rodata
    .align 32
c0125:
        .quad 0x3F80000000000000  # 0.125 as IEEE 754 double

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rsi, %r14            # r14 = n
    movq    %rdi, %r13
    shlq    $1, %r13              # r13 = 2 * tsteps (half-steps)

    # r12 = 8 * n * n (stride_i)
    movq    %r14, %rax
    imulq   %rax, %rax
    shlq    $3, %rax
    movq    %rax, %r12

    # r11 = 8 * n (stride_j)
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r11

    # r10 = n - 2 (max interior index)
    leaq    -2(%r14), %r10

    # r15 = end of vector part over k: 1 + ((n-2) & -4)
    movq    %r10, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r15

    vmovapd c0125(%rip), %ymm15

.Lhalfstep:
    testq   %r13, %r13
    jle     .Ldone

    movq    $1, %r8               # i = 1
.Li:
    movq    $1, %r9               # j = 1
.Lj:
    # offset = 8 * (i * n + j) * n
    movq    %r8, %rax
    imulq   %r14, %rax            # i * n
    addq    %r9, %rax             # i*n + j
    imulq   %r14, %rax            # (i*n+j)*n
    shlq    $3, %rax              # bytes

    leaq    (%rdx,%rax), %rbx     # src_line
    leaq    (%rcx,%rax), %rbp     # dst_line

    # Vector part: k from 1 while k < r15, step 4
    movq    $1, %rsi
.Lkvec:
    cmpq    %r15, %rsi
    jge     .Lkscal

    # Center
    leaq    (%rbx,%rsi,8), %rax
    vmovupd (%rax), %ymm0

    # d_i: (i+1) - 2*center + (i-1)
    # Im
    leaq    (%rbx,%rsi,8), %rax
    subq    %r12, %rax
    vmovupd (%rax), %ymm1

    # Ip
    leaq    (%rbx,%rsi,8), %rax
    addq    %r12, %rax
    vmovupd (%rax), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm1   # Im + Ip
    vsubpd  %ymm0, %ymm1, %ymm1   # Im + Ip - center
    vsubpd  %ymm0, %ymm1, %ymm1   # Im + Ip - 2*center

    # d_j: (j+1) - 2*center + (j-1)
    # Jm
    leaq    (%rbx,%rsi,8), %rax
    subq    %r11, %rax
    vmovupd (%rax), %ymm3

    # Jp
    leaq    (%rbx,%rsi,8), %rax
    addq    %r11, %rax
    vmovupd (%rax), %ymm4

    vaddpd  %ymm3, %ymm4, %ymm3   # Jm + Jp
    vsubpd  %ymm0, %ymm3, %ymm3   # Jm + Jp - center
    vsubpd  %ymm0, %ymm3, %ymm3   # Jm + Jp - 2*center

    # d_k: (k+1) - 2*center + (k-1)
    # Km
    leaq    (%rbx,%rsi,8), %rax
    subq    $8, %rax
    vmovupd (%rax), %ymm5

    # Kp
    leaq    (%rbx,%rsi,8), %rax
    addq    $8, %rax
    vmovupd (%rax), %ymm6

    vaddpd  %ymm5, %ymm6, %ymm5   # Km + Kp
    vsubpd  %ymm0, %ymm5, %ymm5   # Km + Kp - center
    vsubpd  %ymm0, %ymm5, %ymm5   # Km + Kp - 2*center

    # result = center + 0.125 * (d_i + d_j + d_k)
    vaddpd  %ymm1, %ymm3, %ymm1   # d_i + d_j
    vaddpd  %ymm1, %ymm5, %ymm1   # d_i + d_j + d_k
    vmulpd  %ymm15, %ymm1, %ymm1  # 0.125 * sum
    vaddpd  %ymm0, %ymm1, %ymm1   # center + result

    leaq    (%rbp,%rsi,8), %rax
    vmovupd %ymm1, (%rax)

    addq    $4, %rsi
    jmp     .Lkvec

.Lkscal:
    # Scalar part: k from r15 to n-2
    movq    %r15, %rsi
    cmpq    %r10, %rsi
    jg      .Lnextj

.Lkscal_loop:
    # Center
    leaq    (%rbx,%rsi,8), %rax
    vmovsd  (%rax), %xmm0

    # d_i
    leaq    (%rbx,%rsi,8), %rax
    subq    %r12, %rax
    vmovsd  (%rax), %xmm1

    leaq    (%rbx,%rsi,8), %rax
    addq    %r12, %rax
    vmovsd  (%rax), %xmm2

    vaddsd  %xmm1, %xmm2, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1

    # d_j
    leaq    (%rbx,%rsi,8), %rax
    subq    %r11, %rax
    vmovsd  (%rax), %xmm3

    leaq    (%rbx,%rsi,8), %rax
    addq    %r11, %rax
    vmovsd  (%rax), %xmm4

    vaddsd  %xmm3, %xmm4, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3

    # d_k
    leaq    (%rbx,%rsi,8), %rax
    subq    $8, %rax
    vmovsd  (%rax), %xmm5

    leaq    (%rbx,%rsi,8), %rax
    addq    $8, %rax
    vmovsd  (%rax), %xmm6

    vaddsd  %xmm5, %xmm6, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5

    vaddsd  %xmm1, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm1

    vmulsd  c0125(%rip), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    leaq    (%rbp,%rsi,8), %rax
    vmovsd  %xmm1, (%rax)

    addq    $1, %rsi
    cmpq    %r10, %rsi
    jle     .Lkscal_loop

.Lnextj:
    addq    $1, %r9
    cmpq    %r10, %r9
    jle     .Lj

    addq    $1, %r8
    cmpq    %r10, %r8
    jle     .Li

    # Swap A and B
    xchgq   %rdx, %rcx

    decq    %r13
    jg      .Lhalfstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
