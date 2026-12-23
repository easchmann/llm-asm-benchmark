        .text
        .globl bicg
        .type bicg, @function
bicg:
        # System V args:
        #   rdi = m
        #   rsi = n
        #   rdx = A
        #   rcx = s
        #   r8  = q
        #   r9  = p
        #   8(%rsp)  = r
        # (No pushes inside the function, so the stack stays clean.)
        movq    %rcx, %r10          # r10 = s (output)
        movq    %r8,  %r11          # r11 = q (output)
        movq    %r9,  %r8           # r8  = p (input)
        movq    8(%rsp), %r9        # r9  = r (input)

        # Zero-initialize s[0..m-1]
        xorq    %rax, %rax
        xorpd   %xmm0, %xmm0
.Lzero_s:
        movsd   %xmm0, (%r10,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jl      .Lzero_s

        # Zero-initialize q[0..n-1]
        xorq    %rax, %rax
.Lzero_q:
        movsd   %xmm0, (%r11,%rax,8)
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lzero_q

        xorq    %rax, %rax          # i (row index), 0..n-1
        movq    %rdx, %rcx          # running pointer into A (row-major)
.Lrow:
        movsd   (%r9,%rax,8), %xmm0 # xmm0 = r[i]

        movq    %r10, %r12          # &s[j] (kept for reuse each row)
        # rdx currently walks A; we will walk p in parallel
        xorq    %rdx, %rdx          # j = 0
.Lcol:
        movsd   (%rcx,%rdx,8), %xmm1        # xmm1 = A[i][j]
        movsd   (%r8,%rdx,8), %xmm2         # xmm2 = p[j]
        mulsd   %xmm1, %xmm2                # xmm2 = A[i][j]*p[j]
        movsd   (%r11,%rax,8), %xmm3        # xmm3 = q[i]
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%r11,%rax,8)        # q[i] += A[i][j]*p[j]

        mulsd   %xmm0, %xmm1                # xmm1 = A[i][j]*r[i]
        movsd   (%r12,%rdx,8), %xmm3        # xmm3 = s[j]
        addsd   %xmm1, %xmm3
        movsd   %xmm3, (%r12,%rdx,8)        # s[j] += A[i][j]*r[i]

        addq    $1, %rdx
        cmpq    %rdi, %rdx
        jl      .Lcol

        leaq    (%rcx,%rdi,8), %rcx         # advance A to next row
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lrow

        ret
        .size bicg, .-bicg
