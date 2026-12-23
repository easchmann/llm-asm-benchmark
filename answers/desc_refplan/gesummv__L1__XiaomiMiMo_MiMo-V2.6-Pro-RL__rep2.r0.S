# gesummv(n, alpha, beta, A, B, tmp, x, y)
#   n     : %rdi
#   alpha : %xmm0
#   beta  : %xmm1
#   A     : %rsi
#   B     : %rdx
#   tmp   : %rcx
#   x     : %r8
#   y     : %r9
#
# A and B are n x n row-major; tmp, x, y have n elements.
# Only caller-saved registers are used, no stack frame, no calls.

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        # %rdi keeps n for the whole computation
        movq    %rdi, %rax
        andq    $-4, %rax           # %rax = n & ~3 : exclusive vector bound

        xorl    %r10d, %r10d        # i = 0
                                        # %rsi = pointer to row i of A
                                        # %rdx = pointer to row i of B

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2    # accumulator for A row * x
        vxorpd  %ymm3, %ymm3, %ymm3    # accumulator for B row * x
        xorl    %r11d, %r11d            # j = 0

        # ---- vector part: 4 columns per iteration ------------------------
        cmpq    %rax, %r11
        jge     .Lreduce                # n < 4 : nothing to do here

.Lvec:
        vmovupd (%r8,%r11,8), %ymm4         # x[j..j+3]
        vmovupd (%rsi,%r11,8), %ymm5        # A[i][j..j+3]
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx,%r11,8), %ymm5        # B[i][j..j+3]
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

        # ---- horizontal reduction of the 4-wide accumulators -------------
.Lreduce:
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2        # %xmm2[0] = A-row sum

        vextractf128 $1, %ymm3, %xmm6
        vaddpd  %xmm6, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3        # %xmm3[0] = B-row sum

        # ---- scalar tail: remaining columns j..n-1 ----------------------
        cmpq    %rdi, %r11
        jge     .Lrowdone

.Lsca:
        vmovsd  (%r8,%r11,8), %xmm4        # x[j]
        vmovsd  (%rsi,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lsca

        # ---- store results for row i ------------------------------------
.Lrowdone:
        vmovsd  %xmm2, (%rcx,%r10,8)       # tmp[i] = A-row sum
        vmulsd  %xmm2, %xmm0, %xmm6        # alpha * tmp[i]
        vmulsd  %xmm3, %xmm1, %xmm7        # beta  * B-row sum
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9,%r10,8)        # y[i]

        addq    $1, %r10                   # i++
        leaq    (%rsi,%rdi,8), %rsi        # advance to next row of A
        leaq    (%rdx,%rdi,8), %rdx        # advance to next row of B
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv
