# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# y = A^T * (A * x);  tmp[i] = dot(A[i,:], x)
#
# System V: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
# Internal: rdi = remaining rows, rdx = current row of A, r9 = &tmp[i],
#           r10 = column index j, r11 = n & -4 (vector part bound), rsi = n kept

    .text
    .globl atax
atax:
    # r11 = n rounded down to a multiple of 4
    movq    %rsi, %r11
    andq    $-4, %r11

    # ymm4 = zero, used for clearing y and for scalar zero stores
    vxorpd  %ymm4, %ymm4, %ymm4

    # ---- 1. clear y (initial contents undefined) ----
    xorq    %r10, %r10
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_scalar
    vmovupd %ymm4, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %r10
    jae     .Lclear_done
    vmovsd  %xmm4, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- 2. row loop (rdi = m iterations) ----
.Lrow_loop:
    # --- a. dot product s = sum_j A[i][j] * x[j] ---
    xorq    %r10, %r10
    vxorpd  %ymm0, %ymm0, %ymm0        # four-lane partial sums
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_hadd
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_hadd:
    # fold the four lanes into the low double of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # lanes: (a0+a2, a1+a3)
    vpermilpd $1, %xmm0, %xmm1         # swap lanes
    vaddsd  %xmm1, %xmm0, %xmm0        # low lane = total sum
.Ldot_scalar:
    cmpq    %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm0, (%r9)               # tmp[i] = s

    # --- c. y[j] += A[i][j] * s for all j ---
    vbroadcastsd (%r9), %ymm2          # broadcast tmp[i] to all four lanes
    xorq    %r10, %r10
.Lupd_vec:
    cmpq    %r11, %r10
    jae     .Lupd_scalar
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm1        # A[i][j..j+3] * s
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1         # + y[j..j+3]
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_scalar:
    cmpq    %rsi, %r10
    jae     .Lupd_done
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm1        # A[i][j] * s
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1         # + y[j]
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupd_scalar
.Lupd_done:
    # advance to next row: rdx += 8*n bytes; r9 += 8 bytes
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jne     .Lrow_loop

    # ---- 3. ----
    vzeroupper
    ret
