.file   "gesummv.S"
.globl  gesummv
.type   gesummv, @function

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # Save arguments to callee-saved registers
    movq    %rdi, %r14         # n
    movq    %rsi, %r12         # A
    movq    %rdx, %r13         # B
    movq    %rcx, %r15         # tmp (scratch, not needed for output)
    # r8 = x, r9 = y (caller-saved, free to use)
    movsd   %xmm0, -8(%rsp)    # alpha
    movsd   %xmm1, -16(%rsp)   # beta

    xorl    %ebx, %ebx         # i = 0

.Louter:
    cmpq    %r14, %rbx
    jge     .Ldone

    # rax = i * n
    movq    %rbx, %rax
    imulq   %r14, %rax

    # Pointers to row i of A and B
    leaq    0(%r12, %rax, 8), %rcx    # &A[i*n]
    leaq    0(%r13, %rax, 8), %r11    # &B[i*n]

    # Accumulators for dot products
    vxorpd  %ymm6, %ymm6, %ymm6       # acc_a = 0
    vxorpd  %ymm7, %ymm7, %ymm7       # acc_b = 0

    xorl    %r10d, %r10d              # j = 0

.Linner_loop:
    movq    %r14, %rax
    subq    %r10, %rax
    cmpq    $4, %rax
    jl      .Linner_tail

    vmovupd (%rcx, %r10, 8), %ymm0     # A[i*n+j .. j+3]
    vmovupd (%r11, %r10, 8), %ymm1     # B[i*n+j .. j+3]
    vmovupd 0(%r8, %r10, 8), %ymm2     # x[j .. j+3]

    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $4, %r10
    jmp     .Linner_loop

.Linner_tail:
    cmpq    %r10, %r14
    je      .Linner_done

.Linner_tail_loop:
    movsd   0(%r8, %r10, 8), %xmm0
    vmulsd  (%rcx, %r10, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    vmulsd  (%r11, %r10, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    addq    $1, %r10
    cmpq    %r10, %r14
    jne     .Linner_tail_loop

.Linner_done:
    # Reduce ymm6 (4 partial sums) to scalar in xmm6
    vextractf128 $1, %ymm6, %xmm3
    vaddpd    %xmm3, %xmm6, %xmm6      # xmm6 = [S0+S2, S1+S3]
    vmovhlps  %xmm6, %xmm3             # xmm3 = [S1+S3, S1+S3]
    vaddsd    %xmm3, %xmm6, %xmm6      # xmm6[0] = (S0+S2)+(S1+S3)

    # Reduce ymm7 to scalar in xmm7
    vextractf128 $1, %ymm7, %xmm3
    vaddpd    %xmm3, %xmm7, %xmm7      # xmm7 = [S0+S2, S1+S3]
    vmovhlps  %xmm7, %xmm3             # xmm3 = [S1+S3, S1+S3]
    vaddsd    %xmm3, %xmm7, %xmm7      # xmm7[0] = (S0+S2)+(S1+S3)

    # y[i] = alpha * acc_a + beta * acc_b
    movsd     -8(%rsp), %xmm3
    vmulsd    %xmm6, %xmm3, %xmm3
    movsd     -16(%rsp), %xmm4
    vmulsd    %xmm7, %xmm4, %xmm4
    vaddsd    %xmm4, %xmm3, %xmm3

    movsd     %xmm3, 0(%r9, %rbx, 8)

    addq      $1, %rbx
    jmp       .Louter

.Ldone:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
