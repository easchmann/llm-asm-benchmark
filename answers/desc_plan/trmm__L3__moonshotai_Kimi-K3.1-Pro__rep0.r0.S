    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and compute row strides in bytes.
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = &B[i][0], initially B
    leaq    0(,%rdi,8), %rbp        # rbp = aStride = 8*m
    leaq    0(,%rsi,8), %rbx        # rbx = bStride = 8*n

    # rsi = number of bytes handled by four-wide vector loops.
    movq    %rbx, %rsi
    andq    $-32, %rsi              # 8 * (n rounded down to a multiple of 4)

    # Replicate alpha into all four lanes while retaining scalar alpha in xmm0.
    vunpcklpd %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    leaq    (%r14,%rbp), %r11       # pFirst, nominally &A[i+1][i]
    xorl    %r8d, %r8d              # i = 0

.Louter_loop:
    cmpq    %r12, %r8
    jae     .Ldone

    leaq    1(%r8), %r9             # k = i + 1
    cmpq    %r12, %r9
    jae     .Lscale_start           # No below-diagonal entries for this row.

    movq    %r11, %r10              # pA = &A[k][i]
    leaq    (%r15,%rbx), %rdi       # pBk = &B[k][0]

.Lk_loop:
    vbroadcastsd (%r10), %ymm1      # A[k][i] in every lane

    xorl    %eax, %eax              # Byte column offset
    cmpq    %rsi, %rax
    jae     .Linner_tail_check

.Linner_vector:
    vmovupd (%r15,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax)
    addq    $32, %rax
    cmpq    %rsi, %rax
    jb      .Linner_vector

.Linner_tail_check:
    cmpq    %rbx, %rax
    jae     .Lk_next

.Linner_scalar:
    vmovsd  (%r15,%rax), %xmm2
    vmovsd  (%rdi,%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rax)
    addq    $8, %rax
    cmpq    %rbx, %rax
    jb      .Linner_scalar

.Lk_next:
    addq    %rbp, %r10              # Advance to A[k+1][i]
    addq    %rbx, %rdi              # Advance to B[k+1][0]
    incq    %r9
    cmpq    %r12, %r9
    jb      .Lk_loop

.Lscale_start:
    xorl    %eax, %eax
    cmpq    %rsi, %rax
    jae     .Lscale_tail_check

.Lscale_vector:
    vmovupd (%r15,%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax)
    addq    $32, %rax
    cmpq    %rsi, %rax
    jb      .Lscale_vector

.Lscale_tail_check:
    cmpq    %rbx, %rax
    jae     .Lrow_done

.Lscale_scalar:
    vmovsd  (%r15,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rax)
    addq    $8, %rax
    cmpq    %rbx, %rax
    jb      .Lscale_scalar

.Lrow_done:
    addq    %rbx, %r15              # Next output row of B
    leaq    8(%r11,%rbp), %r11      # Next nominal &A[i+1][i]
    incq    %r8
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
