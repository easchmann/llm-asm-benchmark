# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V registers on entry:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Implementation notes:
#   r11 = n & ~3  (end of vectorized part)
#   r10 = column index j
#   rdx = pointer to current row of A, advanced by 8*n per row
#   r9  = pointer to tmp[i], advanced by 8 per row
#   rdi = row counter, counts down from m
#   Only caller-saved registers are used; the stack is not touched.

    .text
    .p2align 4
    .globl atax
    .type  atax, @function
atax:
    # r11 = n rounded down to a multiple of 4
    movq    %rsi, %r11
    andq    $-4, %r11

    # ---------- Clear y (initial contents are undefined) ----------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
.Lclr_vec:
    cmpq    %r11, %r10
    jae     .Lclr_scal
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclr_vec
.Lclr_scal:
    cmpq    %rsi, %r10
    jae     .Lclr_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclr_scal
.Lclr_done:

    # ---------- Row loop ----------
.Lrow:
    # (a) s = dot(A[i], x); accumulate 4 lanes in ymm1
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %r10, %r10
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2      # A[i][j .. j+3]
    vmovupd (%rcx,%r10,8), %ymm3      # x[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_reduce:
    # reduce the four lanes to a scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2     # lanes 2,3
    vaddpd  %xmm2, %xmm1, %xmm1       # (a0+a2, a1+a3)
    vunpckhpd %xmm1, %xmm1, %xmm2     # a1+a3
    vaddsd  %xmm2, %xmm1, %xmm1       # full sum

.Ldot_scal:
    cmpq    %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    jmp     .Ldot_scal

.Ldot_done:
    # (b) tmp[i] = s
    vmovsd  %xmm1, (%r9)
    # broadcast s to all four lanes of ymm1 (from memory, AVX form)
    vbroadcastsd (%r9), %ymm1

    # (c) y[j] += A[i][j] * s  for all j
    xorq    %r10, %r10
.Ly_vec:
    cmpq    %r11, %r10
    jae     .Ly_scal
    vmovupd (%r8,%r10,8), %ymm2       # y[j .. j+3]
    vmovupd (%rdx,%r10,8), %ymm3      # A[i][j .. j+3]
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vec

.Ly_scal:
    cmpq    %rsi, %r10
    jae     .Ly_done
    vmovsd  (%r8,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Ly_scal

.Ly_done:
    # (d) advance row pointer and tmp pointer, next row
    leaq    (%rdx,%rsi,8), %rdx       # A += 8*n
    addq    $8, %r9                   # tmp += 1
    decq    %rdi
    jne     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
