# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# computes s = A^T r  and  q = A p
# A is n x m, row-major: A[i*m + j]; s and p have m elements,
# q and r have n elements.
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp+8]
# GNU assembler, AT&T syntax. AVX (no FMA, no AVX-512).

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # r10 = r (7th argument, on the stack at 8(%rsp))
        movq    8(%rsp), %r10

        # r11 = m & -4  (length of the 4-wide vector part)
        movq    %rdi, %r11
        andq    $-4, %r11

        # ------------------------------------------------------------
        # 1. Clear s[0..m-1] (its initial contents are undefined)
        # ------------------------------------------------------------
        vpxor   %xmm0, %xmm0, %xmm0     # xmm0 = ymm0 = 0.0

        xorq    %rax, %rax              # j = 0
.Lclear_vec:
        cmpq    %r11, %rax
        jae     .Lclear_scalar
        vmovups %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
        addq    $4, %rax
        jmp     .Lclear_vec
.Lclear_scalar:
        cmpq    %rdi, %rax
        jae     .Lclear_done
        vmovsd  %xmm0, (%rcx,%rax,8)    # s[j] = 0 (tail, fewer than 4)
        incq    %rax
        jmp     .Lclear_scalar
.Lclear_done:

        # ------------------------------------------------------------
        # 2. Loop over rows i = 0 .. n-1
        # ------------------------------------------------------------
.Lrow_loop:
        vpxor   %xmm2, %xmm2, %xmm2     # acc (ymm2) = 0.0

        # ymm3 = r[i] broadcast to all lanes
        vbroadcastsd    (%r10), %ymm3

        # ---- vector part: j = 0 .. r11-1, step 4 ----
        xorq    %rax, %rax              # j = 0
.Lvec_loop:
        cmpq    %r11, %rax
        jae     .Lvec_done
        vmovupd (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
        vmovupd (%r9,%rax,8), %ymm5     # p[j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # A * p
        vaddpd  %ymm2, %ymm5, %ymm2     # acc += A * p
        vmulpd  %ymm3, %ymm4, %ymm4     # A * r[i]  (ymm3 kept intact)
        vmovupd (%rcx,%rax,8), %ymm6    # s[j..j+3]
        vaddpd  %ymm4, %ymm6, %ymm6     # s[j..j+3] + A * r[i]
        vmovupd %ymm6, (%rcx,%rax,8)    # store s[j..j+3]
        addq    $4, %rax
        jmp     .Lvec_loop
.Lvec_done:

        # ---- reduce ymm2 to a scalar (sum of its 4 lanes) ----
        vextractf128    $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2     # [d0+d2, d1+d3]
        vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = total sum

        # ---- scalar tail: j = r11 .. m-1 ----
        # xmm4 = A[i][j]; xmm5 = A[i][j]*p[j] (for acc);
        # xmm6 = s[j] + A[i][j]*r[i] (for s).  A*r uses xmm4 * xmm3.
.Lscalar_loop:
        cmpq    %rdi, %rax
        jae     .Lrow_end
        vmovsd  (%rdx,%rax,8), %xmm4    # A[i][j]
        vmovsd  (%r9,%rax,8), %xmm5     # p[j]
        vmulsd  %xmm5, %xmm4, %xmm5     # A[i][j] * p[j]
        vaddsd  %xmm5, %xmm2, %xmm2     # acc += ...
        vmulsd  %xmm3, %xmm4, %xmm4     # A[i][j] * r[i]
        vmovsd  (%rcx,%rax,8), %xmm6    # s[j]
        vaddsd  %xmm4, %xmm6, %xmm6     # s[j] + A[i][j] * r[i]
        vmovsd  %xmm6, (%rcx,%rax,8)    # store s[j]
        incq    %rax
        jmp     .Lscalar_loop

.Lrow_end:
        vmovsd  %xmm2, (%r8)            # q[i] = acc

        # advance A row pointer by 8*m bytes
        movq    %rdi, %rax
        salq    $3, %rax
        addq    %rax, %rdx
        addq    $8, %r10                # next r element
        addq    $8, %r8                 # next q element
        decq    %rsi
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   bicg, . - bicg
