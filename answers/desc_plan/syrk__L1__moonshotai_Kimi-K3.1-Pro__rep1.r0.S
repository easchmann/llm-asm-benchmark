    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and precompute byte strides.
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = m
    movq    %rdx, %r14              # r14 = current C row
    movq    %rcx, %r15              # r15 = original A base
    leaq    (,%rsi,8), %r8          # r8  = 8*m, A row stride
    leaq    (,%rdi,8), %r9          # r9  = 8*n, C row stride
    movq    %rsi, %rdi
    andq    $-4, %rdi               # rdi = m & ~3 (vector limit)
    movq    %r15, %r10              # r10 = current A row i
    xorl    %ebx, %ebx              # i = 0

.Louter_row:
    xorl    %ebp, %ebp              # j = 0
    movq    %r15, %rsi              # rsi = A row j
    movq    %r14, %rdx              # rdx = &C[i][j]

.Lcolumn:
    vxorpd  %ymm2, %ymm2, %ymm2     # packed dot-product accumulator
    xorl    %ecx, %ecx              # k = 0

.Ldot_vector:
    cmpq    %rdi, %rcx
    jge     .Ldot_reduce

    vmovupd (%r10,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rcx
    jmp     .Ldot_vector

.Ldot_reduce:
    # Sum the four accumulator lanes into the low double of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Ldot_tail:
    cmpq    %r13, %rcx
    jge     .Ldot_finished

    vmovsd  (%r10,%rcx,8), %xmm3
    vmulsd  (%rsi,%rcx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rcx
    jmp     .Ldot_tail

.Ldot_finished:
    # C[i][j] = beta*C[i][j] + alpha*dot.
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)

    incq    %rbp                    # ++j
    addq    %r8, %rsi               # next A row j
    addq    $8, %rdx                # next C element
    cmpq    %rbx, %rbp
    jle     .Lcolumn                # continue while j <= i

    addq    %r8, %r10               # next A row i
    addq    %r9, %r14               # next C row
    incq    %rbx                    # ++i
    cmpq    %r12, %rbx
    jl      .Louter_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
