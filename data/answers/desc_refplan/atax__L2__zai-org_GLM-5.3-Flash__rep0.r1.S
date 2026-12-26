# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# computes y = A^T (A x) using tmp as scratch for the intermediate A x.
#
# System V ABI: m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9.
#
# Register usage inside:
#   rdi - remaining row count (m down to 0)
#   rsi - n (unchanged)
#   rdx - pointer to current row of A (advances 8*n bytes per row)
#   rcx - x (unchanged)
#   r8  - y (unchanged)
#   r9  - pointer to tmp[i], advanced 8 bytes per row
#   r10 - column index j
#   r11 - n rounded down to a multiple of 4
#   ymm0 - scalar/dot accumulator, ymm1/ymm2 - temps, ymm3 - broadcast s,
#   ymm5 - zero for clearing y
#
# Uses AVX (256-bit, 4 doubles per vector). No FMA. All vector accesses
# are unaligned-safe. Every loop is tested before its first iteration.

    .text
    .globl atax
    .p2align 4
atax:
    # r11 = n & -4  (end of the 4-wide vector part)
    movq    %rsi, %r11
    andq    $-4, %r11

    # ---- clear y (its initial contents are undefined) ----
    vpxor   %xmm5, %xmm5, %xmm5          # ymm5 = 0
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_scalar
    vmovupd %ymm5, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %r10
    jae     .Lclear_done
    vmovsd  %xmm5, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- main loop over rows i = 0 .. m-1 ----
    # rdi already holds m; rdx = A; r9 = tmp
.Lrow:
    # ---- s = dot(A[i], x) ----
    vxorpd  %ymm0, %ymm0, %ymm0          # 4-lane accumulator
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1          # ymm1 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # ymm0 += ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_reduce:
    # combine the four lanes into one scalar sum
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm1          # xmm1 = l0+l2, l1+l3
    vhaddpd %xmm1, %xmm1, %xmm0          # xmm0 low double = total sum
.Ldot_scalar:
    cmpq    %rsi, %r10
    jae     .Ldot_store
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1  # A[i][j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0          # s += product
    incq    %r10
    jmp     .Ldot_scalar
.Ldot_store:
    vmovsd  %xmm0, (%r9)                 # tmp[i] = s

    # ---- y[j] += A[i][j] * s for all j ----
    vbroadcastsd (%r9), %ymm3            # all 4 lanes = s
    xorl    %r10d, %r10d
.Ly_vec:
    cmpq    %r11, %r10
    jae     .Ly_scalar
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1          # A[i][j..j+3] * s
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2          # y[j..j+3] += product
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vec
.Ly_scalar:
    cmpq    %rsi, %r10
    jae     .Ly_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1          # low lane of ymm3 holds s
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Ly_scalar
.Ly_done:
    # next row: A pointer += 8*n, tmp pointer += 8, counter--
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
