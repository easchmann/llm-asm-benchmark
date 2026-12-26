# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
# y = A^T (A x);  tmp holds the intermediate A x.
# GNU assembler, AT&T syntax, System V x86-64.
#
# Fix vs. previous version: after the 4-lane reduce of the dot
# product, the total must be MOVED into xmm0 (the accumulator
# used by the scalar remainder loop); previously the reduced sum
# stayed in xmm4 and xmm0 only held the upper two lanes, so the
# scalar tail was added to a partial sum and s was wrong.

    .text
    .globl atax
    .type  atax,@function
atax:
    # Args: m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9.
    # rdi = row counter (m), rsi = n, rdx = current row of A,
    # rcx = x, r8 = y, r9 = &tmp[i], r10 = column index j,
    # r11 = n & -4 (end of the 4-wide vector part).

    mov    %rsi, %r11            # r11 = n
    and    $-4,  %r11            # r11 = n & ~3

    # ---- 1. Clear y[0 .. n-1] ----------------------------------------
    vpxor  %ymm0, %ymm0, %ymm0   # zero (both low and upper lanes)
    xor    %r10, %r10            # j = 0
.Lclear_vec:
    cmp    %r11, %r10
    jae    .Lclear_tail
    vmovupd %ymm0, (%r8,%r10,8)  # store 4 zero doubles
    add    $4,   %r10
    jmp    .Lclear_vec
.Lclear_tail:
    cmp    %rsi, %r10
    jae    .Lrow                 # tail cleared -> start main loop
    vmovsd %xmm0, (%r8,%r10,8)   # store 1 zero double
    add    $1,   %r10
    jmp    .Lclear_tail

    # ---- 2. Main loop over rows i = 0 .. m-1 -------------------------
.Lrow:
    # --- a. dot product s = sum_j A[i][j] * x[j] ---
    vpxor  %ymm4, %ymm4, %ymm4   # 4-lane accumulator
    xor    %r10, %r10            # j = 0
.Ldot_vec:
    cmp    %r11, %r10
    jae    .Ldot_reduce
    vmovupd (%rcx,%r10,8), %ymm1 # x[j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2 # A[i][j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm4, %ymm4
    add    $4,   %r10
    jmp    .Ldot_vec
.Ldot_reduce:
    # reduce the 4 lanes into one scalar, result in xmm0
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4   # lanes: a0+a2, a1+a3
    vhaddpd %xmm4, %xmm4, %xmm4  # both lanes: total sum
    vmovapd %xmm4, %xmm0         # s lives in xmm0 from here on
    # scalar remainder j = r11 .. n-1
.Ldot_scal:
    cmp    %rsi, %r10
    jae    .Ldot_done
    vmovsd (%rcx,%r10,8), %xmm1  # x[j]
    vmulsd (%rdx,%r10,8), %xmm1, %xmm1   # * A[i][j]
    vaddsd %xmm1, %xmm0, %xmm0   # s += product
    add    $1,   %r10
    jmp    .Ldot_scal
.Ldot_done:

    # --- b. tmp[i] = s ---
    vmovsd %xmm0, (%r9)

    # --- c. y[j] += A[i][j] * s  for j = 0 .. n-1 ---
    vbroadcastsd (%r9), %ymm3    # broadcast s to 4 lanes (memory operand)
    xor    %r10, %r10            # j = 0
.Ly_vec:
    cmp    %r11, %r10
    jae    .Ly_tail
    vmovupd (%rdx,%r10,8), %ymm1 # A[i][j..j+3]
    vmulpd %ymm3, %ymm1, %ymm1   # A[i][j..j+3] * s
    vmovupd (%r8,%r10,8),  %ymm2 # y[j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)  # store back
    add    $4,   %r10
    jmp    .Ly_vec
.Ly_tail:
    cmp    %rsi, %r10
    jae    .Ly_done
    vmovsd (%rdx,%r10,8), %xmm1  # A[i][j]
    vmulsd %xmm0, %xmm1, %xmm1   # * s
    vaddsd (%r8,%r10,8),  %xmm1, %xmm1   # + y[j]
    vmovsd %xmm1, (%r8,%r10,8)   # y[j] = result
    add    $1,   %r10
    jmp    .Ly_tail
.Ly_done:

    # --- d. next row ---
    lea    (%rdx,%rsi,8), %rdx   # row pointer += 8*n bytes
    add    $8,   %r9             # tmp pointer ++ (one double)
    dec    %rdi
    jne    .Lrow

    vzeroupper
    ret

    .size atax, .-atax
