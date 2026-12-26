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
    mov     r11, rsi
    and     r11, -4

    # ---- clear y (its initial contents are undefined) ----
    vpxor   xmm5, xmm5, xmm5          # ymm5 = 0
    xor     r10, r10
.Lclear_vec:
    cmp     r10, r11
    jae     .Lclear_scalar
    vmovupd %ymm5, (%r8, r10, 8)
    add     r10, 4
    jmp     .Lclear_vec
.Lclear_scalar:
    cmp     r10, rsi
    jae     .Lclear_done
    vmovsd  %xmm5, (%r8, r10, 8)
    inc     r10
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- main loop over rows i = 0 .. m-1 ----
    # rdi already holds m; rdx = A; r9 = tmp
.Lrow:
    # ---- s = dot(A[i], x) ----
    vxorpd  %ymm0, %ymm0, %ymm0       # 4-lane accumulator
    xor     r10, r10
.Ldot_vec:
    cmp     r10, r11
    jae     .Ldot_reduce
    vmovupd (%rdx, r10, 8), %ymm1
    vmovupd (%rcx, r10, 8), %ymm2
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm0, %ymm0, %ymm1
    add     r10, 4
    jmp     .Ldot_vec
.Ldot_reduce:
    # combine the four lanes into one scalar sum
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = lanes 2,3
    vaddpd  %xmm0, %xmm0, %xmm1       # lane0 = l0+l2, lane1 = l1+l3
    vhaddpd %xmm0, %xmm0, %xmm0       # low double = total sum
.Ldot_scalar:
    cmp     r10, rsi
    jae     .Ldot_store
    vmovsd  (%rdx, r10, 8), %xmm1
    vmulsd  (%rcx, r10, 8), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm1
    inc     r10
    jmp     .Ldot_scalar
.Ldot_store:
    vmovsd  %xmm0, (%r9)              # tmp[i] = s

    # ---- y[j] += A[i][j] * s for all j ----
    vbroadcastsd (%r9), %ymm3         # all 4 lanes = s
    xor     r10, r10
.Ly_vec:
    cmp     r10, r11
    jae     .Ly_scalar
    vmovupd (%rdx, r10, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm3       # A[i][j..j+3] * s
    vmovupd (%r8, r10, 8), %ymm2
    vaddpd  %ymm2, %ymm2, %ymm1
    vmovupd %ymm2, (%r8, r10, 8)
    add     r10, 4
    jmp     .Ly_vec
.Ly_scalar:
    cmp     r10, rsi
    jae     .Ly_done
    vmovsd  (%rdx, r10, 8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1       # low lane of ymm3 is s
    vmovsd  (%r8, r10, 8), %xmm2
    vaddsd  %xmm2, %xmm2, %xmm1
    vmovsd  %xmm2, (%r8, r10, 8)
    inc     r10
    jmp     .Ly_scalar
.Ly_done:
    # next row: A pointer += 8*n, tmp pointer += 8, counter--
    lea     (%rdx, rsi, 8), %rdx
    add     $8, %r9
    dec     %rdi
    jnz     .Lrow

    vzeroupper
    ret
