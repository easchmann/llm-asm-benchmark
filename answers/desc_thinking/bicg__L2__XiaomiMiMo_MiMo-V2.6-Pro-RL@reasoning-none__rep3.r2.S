        .text
        .globl bicg
        .type bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbx

        movq    %rdi, %r15          # m
        movq    %rsi, %r14          # n
        movq    %rdx, %r13          # A
        movq    %rcx, %r12          # s
        movq    %r9,  %rbx          # q

        movq    16(%rbp), %r10      # p
        movq    24(%rbp), %r11      # r

        # Zero-initialize s (length m)
        xorq    %rcx, %rcx
        xorpd   %xmm0, %xmm0
.Lzero_s:
        movsd   %xmm0, (%r12,%rcx,8)
        addq    $1, %rcx
        cmpq    %r15, %rcx
        jl      .Lzero_s

        # Zero-initialize q (length n)
        xorq    %rcx, %rcx
.Lzero_q:
        movsd   %xmm0, (%rbx,%rcx,8)
        addq    $1, %rcx
        cmpq    %r14, %rcx
        jl      .Lzero_q

        # Main loop over rows i = 0..n-1
        xorq    %rcx, %rcx          # i (row index)
.Lrow:
        # r[i]
        movsd   (%r11,%rcx,8), %xmm0

        xorq    %rdx, %rdx          # j
.Lcol:
        # load A[i][j]
        movsd   (%r13), %xmm1
        # q[i] += A[i][j]*p[j]
        movsd   (%r10,%rdx,8), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   (%rbx,%rcx,8), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%rbx,%rcx,8)

        # s[j] += A[i][j]*r[i]
        mulsd   %xmm0, %xmm1
        movsd   (%r12,%rdx,8), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, (%r12,%rdx,8)

        addq    $8, %r13            # advance A pointer
        addq    $1, %rdx            # j++
        cmpq    %r15, %rdx
        jl      .Lcol

        addq    $1, %rcx            # i++
        cmpq    %r14, %rcx
        jl      .Lrow

        popq    %rbx
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        popq    %rbp
        ret
        .size bicg, .-bicg
