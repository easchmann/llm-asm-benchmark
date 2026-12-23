# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A is m x n row-major; x,y have n elements; tmp has m elements (scratch).

    .text
    .globl atax
    .type atax, @function
atax:
    # System V args: m=rdi  n=rsi  A=rdx  x=rcx  y=r8  tmp=r9
    # Register plan:
    #   rsi = n (kept throughout)
    #   rcx = x base (kept throughout)
    #   r8  = y base (kept throughout)
    #   rdx = pointer to current row of A, advances by 8*n bytes per row
    #   rdi = row counter (m down to 0)
    #   r9  = pointer to tmp[i], advances by 8 bytes per row
    #   r10 = column index j
    #   r11 = n rounded down to a multiple of 4 (end of vector part)
    mov     r11, rsi
    and     r11, -4

    # ---- 1. Clear y (output only, initial contents undefined) ----
    vxorpd  ymm0, ymm0, ymm0
    xor     r10d, r10d
.Lclear_vec:
    cmp     r10, r11
    jae     .Lclear_scalar
    vmovupd [r8 + r10*8], ymm0
    add     r10, 4
    jmp     .Lclear_vec
.Lclear_scalar:
    cmp     r10, rsi
    jae     .Lclear_done
    vmovsd  [r8 + r10*8], xmm0
    inc     r10
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- 2. Row loop: rdx = A + 8*n*i, r9 = tmp + i ----
.Lrow:
    # --- 2a. Dot product s = sum_j A[i][j] * x[j] ---
    vxorpd  ymm0, ymm0, ymm0
    xor     r10d, r10d
.Ldot_vec:
    cmp     r10, r11
    jae     .Ldot_hadd
    vmovupd ymm1, [rdx + r10*8]
    vmulpd  ymm1, ymm1, [rcx + r10*8]
    vaddpd  ymm0, ymm0, ymm1
    add     r10, 4
    jmp     .Ldot_vec
.Ldot_hadd:
    # reduce 4 lanes to a scalar in xmm0: lane0 holds the total
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0
.Ldot_scalar:
    cmp     r10, rsi
    jae     .Ldot_done
    vmovsd  xmm1, [rdx + r10*8]
    vmulsd  xmm1, xmm1, [rcx + r10*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  [r9], xmm0              # tmp[i] = s

    # --- 2c. y[j] += A[i][j] * s for all j ---
    vbroadcastsd ymm5, [r9]         # broadcast s (from tmp[i]) to 4 lanes
    xor     r10d, r10d
.Lupd_vec:
    cmp     r10, r11
    jae     .Lupd_scalar
    vmovupd ymm1, [rdx + r10*8]
    vmulpd  ymm1, ymm1, ymm5
    vaddpd  ymm1, ymm1, [r8 + r10*8]
    vmovupd [r8 + r10*8], ymm1
    add     r10, 4
    jmp     .Lupd_vec
.Lupd_scalar:
    cmp     r10, rsi
    jae     .Lupd_done
    vmovsd  xmm1, [rdx + r10*8]
    vmulsd  xmm1, xmm1, xmm5
    vmovsd  xmm2, [r8 + r10*8]
    vaddsd  xmm2, xmm2, xmm1
    vmovsd  [r8 + r10*8], xmm2
    inc     r10
    jmp     .Lupd_scalar
.Lupd_done:
    # --- 2d. advance row pointer, tmp pointer, row counter ---
    lea     rdx, [rdx + rsi*8]
    add     r9, 8
    dec     rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
