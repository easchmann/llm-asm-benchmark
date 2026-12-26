    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Preserve n for the outer loop bound
    movq    %rdi, %r10              # r10 = n (original)
    # Compute aligned vector count: rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax

    # Compute row stride in bytes: 8 * n
    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = 8 * n

    # Initialize row index i = 0 in rdi
    xorq    %rdi, %rdi              # i = 0

.Lrow_loop:
    cmpq    %r10, %rdi
    jge     .Ldone

    # Zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2     # A-sum
    vxorpd  %ymm3, %ymm3, %ymm3     # B-sum

    # Vector loop: j = 0, up to rax step 4
    xorq    %r12, %r12              # j = 0 (using r12 for local, but save it first)
    # Actually r12 is callee-saved – use r13 instead
    xorq    %r13, %r13              # j = 0
    cmpq    %rax, %r13
    jge     .Lscalar_loop

.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8,%r13,8), %ymm4
    # A[i][j..j+3] * x
    vmovupd (%rsi,%r13,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    # B[i][j..j+3] * x
    vmovupd (%rdx,%r13,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r13
    cmpq    %rax, %r13
    jl      .Lvector_loop

.Lscalar_loop:
    cmpq    %r10, %r13
    jge     .Lreduce

    # Scalar A
    movsd   (%r8,%r13,8), %xmm4
    movsd   (%rsi,%r13,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    # Scalar B
    movsd   (%rdx,%r13,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3

    incq    %r13
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce A-sum
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    # Reduce B-sum
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    # Store tmp[i]
    movsd   %xmm2, (%rcx,%rdi,8)

    # y[i] = alpha*A + beta*B
    vmovsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9,%rdi,8)

    # Advance row pointers
    addq    %r11, %rsi
    addq    %r11, %rdx

    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
