.text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and compute row strides in bytes.
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # m
    movq    %rdx, %r14              # C
    movq    %rcx, %r15              # A
    leaq    0(, %rsi, 8), %rbp      # A row stride = 8*m
    leaq    0(, %rdi, 8), %rbx      # C row stride = 8*n

    # Number of elements handled by the four-wide vector loop.
    movq    %rsi, %rsi
    andq    $-4, %rsi               # q = m rounded down to a multiple of 4

    movq    %r15, %r10              # pointer to A row i
    movq    %r14, %r11              # pointer to C row i
    xorl    %r8d, %r8d              # i = 0

.Lsyrk_outer:
    xorl    %r9d, %r9d              # j = 0
    movq    %r15, %rax              # pointer to A row j
    movq    %r11, %rcx              # pointer to C(i,j)

.Lsyrk_inner:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector dot-product accumulator
    xorl    %edx, %edx              # k = 0

.Lsyrk_vector_loop:
    cmpq    %rsi, %rdx
    jae     .Lsyrk_reduce

    vmovupd (%r10, %rdx, 8), %ymm3
    vmovupd (%rax, %rdx, 8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rdx
    jmp     .Lsyrk_vector_loop

.Lsyrk_reduce:
    # Reduce four double lanes to the scalar dot product in XMM2.
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

.Lsyrk_tail_loop:
    cmpq    %r13, %rdx
    jae     .Lsyrk_update

    vmovsd  (%r10, %rdx, 8), %xmm3
    vmulsd  (%rax, %rdx, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rdx
    jmp     .Lsyrk_tail_loop

.Lsyrk_update:
    # C(i,j) = alpha*dot + beta*C(i,j)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rcx), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)

    addq    %rbp, %rax              # advance to A row j+1
    addq    $8, %rcx                # advance to C(i,j+1)
    incq    %r9
    cmpq    %r8, %r9
    jbe     .Lsyrk_inner            # continue while j <= i

    addq    %rbp, %r10              # advance to A row i+1
    addq    %rbx, %r11              # advance to C row i+1
    incq    %r8
    cmpq    %r12, %r8
    jb      .Lsyrk_outer

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
