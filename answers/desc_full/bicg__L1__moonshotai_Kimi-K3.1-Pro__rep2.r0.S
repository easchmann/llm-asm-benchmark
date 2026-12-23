    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    #   8(%rsp) = r
    movq    8(%rsp), %r10
    pushq   %rbx

    # Number of elements handled by four-wide vector loops.
    movq    %rdi, %rbx
    andq    $-4, %rbx

    # Zero s[0..m-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_s_vector:
    cmpq    %rbx, %rax
    jae     .Lzero_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_s_vector

.Lzero_s_scalar:
    cmpq    %rdi, %rax
    jae     .Lrows_ready
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_s_scalar

.Lrows_ready:
    xorl    %r11d, %r11d          # row index i

.Lrow_loop:
    vbroadcastsd (%r10,%r11,8), %ymm2   # r[i]
    vxorpd  %ymm0, %ymm0, %ymm0         # q accumulators
    xorl    %eax, %eax                  # column index j

    # Compute four columns at once, updating both q and s.
.Lrow_vector:
    cmpq    %rbx, %rax
    jae     .Lreduce_q

    vmovupd (%rdx,%rax,8), %ymm1        # A[i,j..j+3]
    vmulpd  (%r9,%rax,8), %ymm1, %ymm3  # A * p
    vaddpd  %ymm3, %ymm0, %ymm0

    vmulpd  %ymm2, %ymm1, %ymm1         # r[i] * A
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_q:
    # Reduce the four q accumulators to one scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three columns.
.Lrow_scalar:
    cmpq    %rdi, %rax
    jae     .Lrow_finish

    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar

.Lrow_finish:
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i]

    leaq    (%rdx,%rdi,8), %rdx         # advance to the next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
