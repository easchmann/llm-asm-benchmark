# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# computes s = A^T r  and  q = A p
# A is n x m, row-major: A[i*m + j]; s has m elements, q has n elements.
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp+8]
# GNU assembler, AT&T syntax. AVX only (no FMA needed).

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # r10 = r (7th argument, on the stack)
        mov     r10, 8(%rsp)

        # r11 = m & -4  (length of the 4-wide vector part)
        mov     r11, rdi
        and     r11, -4

        # ------------------------------------------------------------
        # 1. Clear s[0..m-1] (its initial contents are undefined)
        # ------------------------------------------------------------
        vpxor   xmm0, xmm0, xmm0        # xmm0 = ymm0 = 0.0

        xor     eax, eax                # j = 0
.Lclear_vec:
        cmp     rax, r11
        jae     .Lclear_scalar
        vmovups %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
        add     rax, 4
        jmp     .Lclear_vec
.Lclear_scalar:
        cmp     rax, rdi
        jae     .Lclear_done
        vmovsd  %xmm0, (%rcx,%rax,8)    # s[j] = 0 (tail, j < 4 elements)
        inc     rax
        jmp     .Lclear_scalar
.Lclear_done:

        # ------------------------------------------------------------
        # 2. Loop over rows i = 0 .. n-1
        # ------------------------------------------------------------
.Lrow_loop:
        vpxor   xmm2, xmm2, xmm2        # acc (ymm2) = 0.0

        # ymm3 = r[i] broadcast to all lanes
        vbroadcastsd %ymm3, (%r10)

        # ---- vector part: j = 0 .. r11-1, step 4 ----
        xor     eax, eax                # j = 0
.Lvec_loop:
        cmp     rax, r11
        jae     .Lvec_done
        vmovupd (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
        vmovupd (%r9,%rax,8), %ymm5     # p[j..j+3]
        vmulpd  %ymm5, %ymm4, %ymm5     # A * p
        vaddpd  %ymm2, %ymm2, %ymm5     # acc += A * p
        vmulpd  %ymm4, %ymm4, %ymm3     # A * r[i]
        vaddpd  %ymm4, %ymm4, (%rcx,%rax,8)   # s[j..j+3] + A * r[i]
        vmovupd %ymm4, (%rcx,%rax,8)    # store s[j..j+3]
        add     rax, 4
        jmp     .Lvec_loop
.Lvec_done:

        # ---- reduce ymm2 to a scalar (sum of its 4 lanes) ----
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2     # [d0+d2, d1+d3]
        vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = total sum

        # ---- scalar tail: j = r11 .. m-1 ----
.Lscalar_loop:
        cmp     rax, rdi
        jae     .Lrow_end
        vmovsd  (%rdx,%rax,8), %xmm4    # A[i][j]
        vmovsd  (%r9,%rax,8), %xmm5     # p[j]
        vmulsd  %xmm5, %xmm4, %xmm4     # A[i][j] * p[j]
        vaddsd  %xmm4, %xmm2, %xmm2     # acc += ...
        vmovsd  (%rcx,%rax,8), %xmm5    # s[j]
        vmulsd  %xmm3, %xmm4, %xmm4     # A[i][j] * r[i]
        vaddsd  %xmm4, %xmm5, %xmm5     # s[j] + A[i][j] * r[i]
        vmovsd  %xmm5, (%rcx,%rax,8)    # store s[j]
        inc     rax
        jmp     .Lscalar_loop

.Lrow_end:
        vmovsd  %xmm2, (%r8)            # q[i] = acc

        # advance A row pointer by 8*m bytes
        mov     rax, rdi
        shl     rax, 3
        add     rdx, rax
        add     r10, 8                  # next r element
        add     r8, 8                   # next q element
        dec     rsi
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   bicg, . - bicg
