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

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # m
    movq    %rdx, %r14              # current row of C
    movq    %rcx, %r15              # base of A
    movq    %rcx, %rbp              # current row A[i, :]

    leaq    (,%r12,8), %r11         # n * sizeof(double)
    leaq    (,%r13,8), %rdx         # m * sizeof(double)

    xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
    xorl    %r8d, %r8d              # j = 0
    movq    %r15, %r9               # A[j, :], initially A[0, :]

.Lcol_loop:
    movq    %rbp, %r10              # walking pointer into A[i, :]
    movq    %r13, %rcx              # remaining elements in dot product
    vxorpd  %ymm2, %ymm2, %ymm2     # four partial dot-product sums

    cmpq    $4, %rcx
    jb      .Lreduce_dot

.Ldot_vector_loop:
    vmovupd (%r10), %ymm3
    vmulpd  (%r9), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %r10
    addq    $32, %r9
    subq    $4, %rcx

    cmpq    $4, %rcx
    jnb     .Ldot_vector_loop

.Lreduce_dot:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # low double is the vector sum

    testq   %rcx, %rcx
    jz      .Ldot_finished

.Ldot_scalar_loop:
    vmovsd  (%r10), %xmm3
    vmulsd  (%r9), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    $8, %r10
    addq    $8, %r9
    decq    %rcx
    jnz     .Ldot_scalar_loop

.Ldot_finished:
    # C[i,j] = alpha * dot(A[i,:], A[j,:]) + beta * C[i,j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r14,%r8,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r8,8)

    # r9 already points to A[j+1, :].
    incq    %r8
    cmpq    %r8, %rbx
    jge     .Lcol_loop              # continue while j <= i

    addq    %r11, %r14              # next row of C
    addq    %rdx, %rbp              # next row of A
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrow_loop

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
