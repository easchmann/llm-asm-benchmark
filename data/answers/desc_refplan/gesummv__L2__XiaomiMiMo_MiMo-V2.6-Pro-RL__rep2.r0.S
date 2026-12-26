        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        # System V AMD64 ABI:
        #   rdi = n, xmm0 = alpha, xmm1 = beta
        #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
        # A, B are row-major n x n; tmp, x, y have n elements.

        movq    %rdi, %rax
        andq    $-4, %rax                 # rax = n & -4 : end of the vector part
        xorl    %r10d, %r10d              # i = 0

.Lrow:
        cmpq    %rdi, %r10                # while (i < n)
        jge     .Ldone

        vpxor   %ymm2, %ymm2, %ymm2       # vector accumulator for A row
        vpxor   %ymm3, %ymm3, %ymm3       # vector accumulator for B row
        vxorpd  %ymm7, %ymm7, %ymm7       # scalar accumulator sumA = 0
        vxorpd  %ymm8, %ymm8, %ymm8       # scalar accumulator sumB = 0

        xorl    %r11d, %r11d              # j = 0
        cmpq    %rax, %r11
        jge     .Lreduce                  # no vector part when n < 4

.Lvec:
        vmovupd (%r8,%r11,8), %ymm4       # x[j .. j+3]
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2       # sumA += A[i][j..j+3] * x[j..j+3]
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3       # sumB += B[i][j..j+3] * x[j..j+3]
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

.Lreduce:
        # fold the four partial sums of ymm2/ymm3 into the scalar accumulators
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2       # xmm2 = [a0+a2, a1+a3]
        vpermilpd $1, %xmm2, %xmm4        # xmm4[0] = a1+a3
        vaddsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm4
        vaddsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8

.Lscalar:                                # j runs from (n & -4) up to n
        cmpq    %rdi, %r11
        jge     .Lacc
        vmovsd  (%r8,%r11,8), %xmm5
        vmulsd  (%rsi,%r11,8), %xmm5, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7       # sumA += A[i][j] * x[j]
        vmulsd  (%rdx,%r11,8), %xmm5, %xmm6
        vaddsd  %xmm6, %xmm8, %xmm8       # sumB += B[i][j] * x[j]
        incq    %r11
        jmp     .Lscalar

.Lacc:
        vmovsd  %xmm7, (%rcx,%r10,8)      # tmp[i] = sumA
        vmulsd  %xmm0, %xmm7, %xmm5       # alpha * sumA
        vmulsd  %xmm1, %xmm8, %xmm6       # beta  * sumB
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9,%r10,8)       # y[i]

        leaq    (%rsi,%rdi,8), %rsi       # next row of A (stride 8*n)
        leaq    (%rdx,%rdi,8), %rdx       # next row of B (stride 8*n)
        incq    %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   gesummv, .-gesummv
