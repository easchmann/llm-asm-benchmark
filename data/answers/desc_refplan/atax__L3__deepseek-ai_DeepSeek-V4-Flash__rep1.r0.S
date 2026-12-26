    .text
    .globl atax

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # ---------- Clear y ----------
    # r10 = j, r11 = n & -4  (multiple of 4 below)
    movq    %rsi, %r11
    andq    $-4, %r11
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scalar_pre
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec

.Lclear_scalar_pre:
    cmpq    %rsi, %r10
    jge     .Lafter_clear
.Lclear_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lclear_scalar
.Lafter_clear:

    # ---------- Outer row loop ----------
    movq    %rdi, %rdi          # rdi = m (remaining row count)
    # rdx already points to A
    # r9 already points to tmp
.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    # ---- compute dot product s = sum A[i][j]*x[j] ----
    vxorpd  %ymm4, %ymm4, %ymm4      # ymm4 = 4 partial sums
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_scalar_pre
    vmovupd (%rdx,%r10,8), %ymm0
    vmovupd (%rcx,%r10,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_scalar_pre:
    # reduce ymm4 to scalar in xmm5
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovddup %xmm4, %xmm4       # duplicate scalar to lower
    # now xmm4[0] = scalar sum
    # scalar tail
    cmpq    %rsi, %r10
    jge     .Ldot_done
.Ldot_scalar:
    vmovsd  (%rdx,%r10,8), %xmm0
    vmovsd  (%rcx,%r10,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Ldot_scalar
.Ldot_done:
    # store s = xmm4[0] to tmp[i] (r9)
    vmovsd  %xmm4, (%r9)

    # ---- update y[j] += A[i][j]*s ----
    # broadcast s to all lanes
    vbroadcastsd (%r9), %ymm5     # 4 copies of s
    xorl    %r10d, %r10d
.Lupdate_vec:
    cmpq    %r11, %r10
    jge     .Lupdate_scalar_pre
    vmovupd (%rdx,%r10,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_vec

.Lupdate_scalar_pre:
    cmpq    %rsi, %r10
    jge     .Lupdate_done
.Lupdate_scalar:
    vmovsd  (%rdx,%r10,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lupdate_scalar
.Lupdate_done:

    # ---- advance pointers, decrement row count ----
    leaq    (%rdx,%rsi,8), %rdx   # A += n * 8
    addq    $8, %r9               # tmp++
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
