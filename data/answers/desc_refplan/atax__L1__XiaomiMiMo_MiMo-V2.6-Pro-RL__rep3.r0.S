#
#  void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
#  System V AMD64:  rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
#
#  All used registers are caller-saved (rdi, rsi, rax, rdx, rcx, r8, r9, r10, r11,
#  ymm0-ymm4 / xmm0-xmm4), so nothing is pushed and the stack is not touched.
#
#  rdx   points at the current row of A  (advances by 8*n bytes per row)
#  rdi   counts the remaining rows
#  r9    points at tmp[i]                 (advances by 8 bytes per row)
#  r10   column index j
#  r11   n & ~3   -> end of the 4-wide vector loops
#  rax   n & ~7   -> end of the unrolled 8-wide vector loops
#
#  Vector code uses AVX/AVX2 256-bit instructions (4 doubles per ymm).
#  No FMA is used (not in the allowed ISA).
#

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:

        # ---- precompute the vector loop bounds -------------------------------
        movq    %rsi, %r11
        andq    $-4, %r11               # r11 = n & ~3
        movq    %rsi, %rax
        andq    $-8, %rax               # rax = n & ~7

        # ---- y = 0 ----------------------------------------------------------
        vpxor   %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jae     .Ly0_scalar
.Ly0_vec:
        vmovupd %ymm0, (%r8, %r10, 8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Ly0_vec
.Ly0_scalar:
        cmpq    %rsi, %r10
        jae     .Ly0_done
.Ly0_s:
        vmovsd  %xmm0, (%r8, %r10, 8)
        addq    $1, %r10
        cmpq    %rsi, %r10
        jb      .Ly0_s
.Ly0_done:

        # ======================================================================
        #  row loop
        # ======================================================================
.Lrow:

        # ---- tmp[i] = sum_j A[i][j] * x[j]  ---------------------------------
        vpxor   %ymm1, %ymm1, %ymm1              # four partial sums
        xorq    %r10, %r10
        cmpq    %rax, %r10
        jae     .Ldot_tail4

.Ldot_vec8:                                     # 8 columns per iteration
        vmovupd (%rdx, %r10, 8), %ymm2
        vmovupd (%rcx, %r10, 8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd 32(%rdx, %r10, 8), %ymm2
        vmovupd 32(%rcx, %r10, 8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %r10
        cmpq    %rax, %r10
        jb      .Ldot_vec8

.Ldot_tail4:                                    # up to 4 remaining vector cols
        cmpq    %r11, %r10
        jae     .Ldot_reduce
.Ldot_vec4:
        vmovupd (%rdx, %r10, 8), %ymm2
        vmovupd (%rcx, %r10, 8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Ldot_vec4

.Ldot_reduce:                                   # horizontal sum -> xmm1[0]
        vextractf128 $1, %ymm1, %xmm2           # lanes 2,3
        vaddpd  %xmm2, %xmm1, %xmm1             # [l0+l2, l1+l3]
        vpermilpd $1, %xmm1, %xmm2              # swap halves
        vaddsd  %xmm2, %xmm1, %xmm1             # total in xmm1[0]

        cmpq    %rsi, %r10
        jae     .Ldot_scalar_done
.Ldot_scalar:                                   # j = (n mod 4) tail
        vmovsd  (%rdx, %r10, 8), %xmm2
        vmulsd  (%rcx, %r10, 8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $1, %r10
        cmpq    %rsi, %r10
        jb      .Ldot_scalar
.Ldot_scalar_done:
        vmovsd  %xmm1, (%r9)                    # tmp[i] = s


        # ---- y[j] += A[i][j] * tmp[i]  -------------------------------------
        vbroadcastsd (%r9), %ymm4               # s in all four lanes
        xorq    %r10, %r10
        cmpq    %rax, %r10
        jae     .Ly_tail4

.Ly_vec8:                                       # 8 columns per iteration
        vmovupd (%rdx, %r10, 8), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vmovupd (%r8, %r10, 8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r8, %r10, 8)
        vmovupd 32(%rdx, %r10, 8), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vmovupd 32(%r8, %r10, 8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, 32(%r8, %r10, 8)
        addq    $8, %r10
        cmpq    %rax, %r10
        jb      .Ly_vec8

.Ly_tail4:                                      # up to 4 remaining vector cols
        cmpq    %r11, %r10
        jae     .Ly_scalar
.Ly_vec4:
        vmovupd (%rdx, %r10, 8), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vmovupd (%r8, %r10, 8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r8, %r10, 8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Ly_vec4

.Ly_scalar:                                     # j = (n mod 4) tail
        cmpq    %rsi, %r10
        jae     .Ly_done
.Ly_s:
        vmovsd  (%rdx, %r10, 8), %xmm2
        vmulsd  %xmm4, %xmm2, %xmm2             # xmm4[0] == s
        vaddsd  (%r8, %r10, 8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8, %r10, 8)
        addq    $1, %r10
        cmpq    %rsi, %r10
        jb      .Ly_s
.Ly_done:

        # ---- next row -------------------------------------------------------
        leaq    (%rdx, %rsi, 8), %rdx           # rdx += 8*n  (next row of A)
        addq    $8, %r9                         # next tmp[i]
        subq    $1, %rdi
        jne     .Lrow

        vzeroupper
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
