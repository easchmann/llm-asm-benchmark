# void atax(long m, long n, const double *A, const double *x, const double *y, double *tmp)
# A is m x n row-major; x,y have n elements; tmp has m elements (scratch).
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl atax
    .type atax, @function
atax:
    # Args: m=%rdi  n=%rsi  A=%rdx  x=%rcx  y=%r8  tmp=%r9
    # Register plan:
    #   %rsi = n (kept throughout)
    #   %rcx = x base, %r8 = y base (kept throughout)
    #   %rdx = pointer to current row of A, advances by 8*n bytes per row
    #   %rdi = row counter (m down to 0)
    #   %r9  = pointer to tmp[i], advances 8 bytes per row
    #   %r10 = column index j
    #   %r11 = n rounded down to a multiple of 4 (end of vector part)
    mov     %rsi, %r11
    and     $-4, %r11

    # ---- 1. Clear y (output only, initial contents undefined) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lclear_vec:
    cmp     %r11, %r10
    jae     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    add     $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmp     %rsi, %r10
    jae     .Lclear_done
    vmovsd  %xmm0, (%r8,%r10,8)
    inc     %r10
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- 2. Row loop: %rdx = A + 8*n*i, %r9 = tmp + i ----
.Lrow:
    # --- 2a. Dot product s = sum_j A[i][j] * x[j] ---
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Ldot_vec:
    cmp     %r11, %r10
    jae     .Ldot_hadd
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r10
    jmp     .Ldot_vec
.Ldot_hadd:
    # reduce 4 lanes to a scalar in xmm0: lane0 holds the total
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # {s0+s2, s1+s3}
    vhaddpd %xmm0, %xmm0, %xmm0        # both lanes = total; lane0 = total
.Ldot_scalar:
    cmp     %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm0, (%r9)               # tmp[i] = s

    # --- 2c. y[j] += A[i][j] * s for all j ---
    vbroadcastsd (%r9), %ymm5          # broadcast s (tmp[i]) to 4 lanes
    xorl    %r10d, %r10d
.Lupd_vec:
    cmp     %r11, %r10
    jae     .Lupd_scalar
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    add     $4, %r10
    jmp     .Lupd_vec
.Lupd_scalar:
    cmp     %rsi, %r10
    jae     .Lupd_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    inc     %r10
    jmp     .Lupd_scalar
.Lupd_done:
    # --- 2d. advance row pointer, tmp pointer, row counter ---
    lea     (%rdx,%rsi,8), %rdx
    add     $8, %r9
    dec     %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
