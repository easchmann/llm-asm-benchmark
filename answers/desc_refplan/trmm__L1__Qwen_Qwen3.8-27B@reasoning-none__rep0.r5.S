    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    movq    %rdi, %r13          # r13 = m
    movq    %rsi, %r14          # r14 = n
    # A in rdx, B in rcx, alpha in xmm0

    # r12 = n & ~3
    movq    %r14, %r12
    andq    $-4, %r12

    # ymm0 = alpha broadcast
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %ymm0, %xmm0, %ymm0

    xorl    %r9d, %r9d          # r9 = i

.Louter:
    cmpq    %r13, %r9
    jge     .Ldone

    # r8 = &B[i][0]
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    0(,%rax,8), %rax
    addq    %rcx, %rax
    movq    %rax, %r8

    # r10 = &B[i+1][0]
    leaq    1(%r9), %r10
    movq    %r14, %rax
    imulq   %r10, %rax
    leaq    0(,%rax,8), %rax
    addq    %rcx, %rax

    # r11 = &A[i+1][i]
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %r9, %rax
    leaq    0(,%rax,8), %rax
    addq    %rdx, %rax

    # Strides
    leaq    0(,%r13,8), %rbx    # rbx = m*8
    leaq    0(,%r14,8), %r11    # r11 = n*8

    # ymm3 = B[i][0..3]
    vmovupd (%r8), %ymm3

    movq    %r10, %r15          # r15 = k

.Lk_loop:
    cmpq    %r13, %r15
    jge     .Lk_loop_done

    vmovsd  (%rax), %xmm2
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %ymm2, %xmm2, %ymm2

    vmovupd (%r10), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    %rbx, %r10
    addq    %rbx, %rax
    addq    $1, %r15
    jmp     .Lk_loop

.Lk_loop_done:
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)

    # Scalar tail
    movq    %r12, %r15          # r15 = j

.Lscalar_tail:
    cmpq    %r14, %r15
    jge     .Lscalar_done

    # rax = &B[i][j]
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %rcx, %rax
    vmovsd  (%rax), %xmm3

    leaq    1(%r9), %r10        # r10 = k

.Lscalar_k_loop:
    cmpq    %r13, %r10
    jge     .Lscalar_k_done

    # rax = &A[k][i]
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %r9, %rax
    leaq    0(,%rax,8), %rax
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm1

    # rax = &B[k][j]
    movq    %r14, %rax
    imulq   %r10, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %rcx, %rax
    vmovsd  (%rax), %xmm2

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    addq    $1, %r10
    jmp     .Lscalar_k_loop

.Lscalar_k_done:
    vmulsd  %xmm0, %xmm3, %xmm3

    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %rcx, %rax
    vmovsd  %xmm3, (%rax)

    addq    $1, %r15
    jmp     .Lscalar_tail

.Lscalar_done:
    addq    $1, %r9
    jmp     .Louter

.Ldone:
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size trmm, .-trmm
