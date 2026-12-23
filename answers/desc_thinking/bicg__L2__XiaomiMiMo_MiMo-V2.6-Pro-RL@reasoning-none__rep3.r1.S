Here is the complete `.S` file (as pure text, one code block):

\\begin{verbatim}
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

        # Zero-initialize s (length m), scalars
        xorq    %rax, %rax
        xorpd   %xmm1, %xmm1
.Lzero_s:
        movsd   %xmm1, (%r12,%rax,8)
        addq    $1, %rax
        cmpq    %r15, %rax
        jl      .Lzero_s

        # Zero-initialize q (length n), scalars
        xorq    %rax, %rax
.Lzero_q:
        movsd   %xmm1, (%rbx,%rax,8)
        addq    $1, %rax
        cmpq    %r14, %rax
        jl      .Lzero_q

        # Main loop over rows i = 0..n-1
        xorq    %rcx, %rcx          # i (row index)
.Lrow:
        # r[i]
        movsd   (%r11,%rcx,8), %xmm0
        movddup %xmm0, %xmm0        # replicate r[i] into both lanes
        unpcklpd %xmm0, %xmm0       # ensure xmm0 = [r[i], r[i]]

        xorq    %rdx, %rdx          # j
.Lcol:
        # A[i][j]
        movsd   (%r13), %xmm1
        # p[j]
        movsd   (%r10,%rdx,8), %xmm2

        # q[i] += A[i][j]*p[j]
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, (%rbx,%rcx,8)

        # s[j] += A[i][j]*r[i]
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, (%r12,%rdx,8)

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
\\end{verbatim}
