    .text
    .p2align 4
    .globl syrk
    .type syrk, @function
syrk:
    # Arguments:
    #   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    #   rdx = C, rcx = A

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    xorl    %ebx, %ebx              # i = 0
    movq    %rcx, %r12              # r12 = &A[i,0]
    movq    %rdx, %r13              # r13 = &C[i,0]

.Louter_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    xorl    %r8d, %r8d              # j = 0
    movq    %rcx, %r14              # r14 = &A[j,0], initially row 0

.Linner_loop:
    # Compute the dot product of A rows i and j.
    movq    %r12, %rax              # A_i cursor
    movq    %r14, %r10              # A_j cursor
    movq    %rsi, %r9               # remaining element count

    vxorpd  %ymm2, %ymm2, %ymm2     # four vector accumulators
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    cmpq    $16, %r9
    jl      .Lcheck_four

    .p2align 4
.Ldot_sixteen:
    vmovupd   0(%rax), %ymm6
    vmulpd    0(%r10), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd  32(%rax), %ymm6
    vmulpd   32(%r10), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm3, %ymm3

    vmovupd  64(%rax), %ymm6
    vmulpd   64(%r10), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm4, %ymm4

    vmovupd  96(%rax), %ymm6
    vmulpd   96(%r10), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm5, %ymm5

    addq    $128, %rax
    addq    $128, %r10
    subq    $16, %r9
    cmpq    $16, %r9
    jge     .Ldot_sixteen

.Lcheck_four:
    # Combine the accumulators used by the unrolled loop.
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    cmpq    $4, %r9
    jl      .Lreduce_dot

    .p2align 4
.Ldot_four:
    vmovupd (%rax), %ymm6
    vmulpd  (%r10), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %r10
    subq    $4, %r9
    cmpq    $4, %r9
    jge     .Ldot_four

.Lreduce_dot:
    # Reduce four vector lanes to the scalar in the low lane of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    testq   %r9, %r9
    jz      .Ldot_complete

.Ldot_tail:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r10), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    addq    $8, %rax
    addq    $8, %r10
    decq    %r9
    jnz     .Ldot_tail

.Ldot_complete:
    # C[i,j] = beta * C[i,j] + alpha * dot(A_i, A_j).
    vmovsd  (%r13,%r8,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r8,8)

    leaq    (%r14,%rsi,8), %r14     # advance A_j by one row
    incq    %r8                     # ++j
    cmpq    %rbx, %r8
    jle     .Linner_loop            # continue while j <= i

    leaq    (%r12,%rsi,8), %r12     # advance A_i by one row
    leaq    (%r13,%rdi,8), %r13     # advance C_i by one row
    incq    %rbx                    # ++i
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
