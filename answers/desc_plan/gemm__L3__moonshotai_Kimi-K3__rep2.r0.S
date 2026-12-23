    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Computes C[i][j] = beta*C[i][j] + sum_k (alpha*A[i][k]) * B[k][j]
# Row-major: element (i,j) of a c-column matrix is at base + 8*(i*c + j).
#
# Register use inside:
#   rbx  = pointer to C row i            (callee-saved)
#   r8   = pointer to A row i
#   r9   = B base (fixed)
#   r12  = row stride of B/C = 8*nj      (callee-saved)
#   r13  = row stride of A   = 8*nk      (callee-saved)
#   r14  = nj & -16                      (callee-saved)
#   r15  = nj & -4                       (callee-saved)
#   rdi  = i countdown, rsi = nj, rdx = nk
#   r11  = j, r10 = k, rcx = &B[k][j0] inside k loops
#   ymm0/xmm0 = alpha x4, ymm1/xmm1 = beta x4
#   ymm2..ymm5 = C accumulators, ymm6..ymm10 = temps
#
# Per row, j is covered by: 16-wide tiles, then 4-wide tiles, then scalar.
# The k loops accumulate in ascending order with separate multiply+add,
# matching the reference operation sequence.

    .p2align 4
gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm0          # ymm0 = { alpha, alpha, alpha, alpha }
    vbroadcastsd %xmm1, %ymm1          # ymm1 = { beta,  beta,  beta,  beta  }

    mov     %rcx, %rbx                 # rbx = &C[0][0]
    mov     %rsi, %r12
    shl     $3, %r12                   # r12 = 8*nj
    mov     %rdx, %r13
    shl     $3, %r13                   # r13 = 8*nk
    mov     %rsi, %r14
    and     $-16, %r14                 # bound for 16-wide phase
    mov     %rsi, %r15
    and     $-4, %r15                  # bound for 4-wide phase

# ------------------------- outer loop over i -------------------------
    .p2align 4
.Lrow:
    xor     %r11d, %r11d               # j = 0

# ---------------- phase A: 16 columns per iteration ----------------
.LpA:
    cmp     %r14, %r11
    jae     .LpB                       # while (j < (nj & -16))

    vmovupd (%rbx,%r11,8), %ymm2       # accumulators = beta * C[i][j..j+15]
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd 32(%rbx,%r11,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd 64(%rbx,%r11,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd 96(%rbx,%r11,8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5

    lea     (%r9,%r11,8), %rcx         # rcx = &B[0][j]
    xor     %r10d, %r10d               # k = 0
.LkA:
    vmovapd %ymm0, %ymm6
    vbroadcastsd (%r8,%r10,8), %ymm7   # ymm7 = A[i][k] x4
    vmulpd  %ymm7, %ymm6, %ymm6        # ymm6 = alpha * A[i][k]
    vmulpd  (%rcx), %ymm6, %ymm7       # (alpha*A) * B[k][j+0..3]
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  32(%rcx), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    vmulpd  64(%rcx), %ymm6, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    vmulpd  96(%rcx), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm5, %ymm5
    add     %r12, %rcx                 # next row of B
    inc     %r10
    cmp     %rdx, %r10
    jb      .LkA

    vmovupd %ymm2, (%rbx,%r11,8)
    vmovupd %ymm3, 32(%rbx,%r11,8)
    vmovupd %ymm4, 64(%rbx,%r11,8)
    vmovupd %ymm5, 96(%rbx,%r11,8)
    add     $16, %r11
    jmp     .LpA

# ----------------- phase B: 4 columns per iteration -----------------
.LpB:
    cmp     %r15, %r11
    jae     .LpC                       # while (j < (nj & -4))

    vmovupd (%rbx,%r11,8), %ymm2       # accumulator = beta * C[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2

    lea     (%r9,%r11,8), %rcx
    xor     %r10d, %r10d
.LkB:
    vmovapd %ymm0, %ymm6
    vbroadcastsd (%r8,%r10,8), %ymm7
    vmulpd  %ymm7, %ymm6, %ymm6        # alpha * A[i][k]
    vmulpd  (%rcx), %ymm6, %ymm7       # * B[k][j..j+3]
    vaddpd  %ymm7, %ymm2, %ymm2
    add     %r12, %rcx
    inc     %r10
    cmp     %rdx, %r10
    jb      .LkB

    vmovupd %ymm2, (%rbx,%r11,8)
    add     $4, %r11
    jmp     .LpB

# ------------- phase C: scalar remainder (0..3 columns) -------------
.LpC:
    cmp     %rsi, %r11
    jae     .Lrowend                   # while (j < nj)

    vmovsd  (%rbx,%r11,8), %xmm2       # accumulator = beta * C[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2

    lea     (%r9,%r11,8), %rcx
    xor     %r10d, %r10d
.LkC:
    vmovapd %xmm0, %xmm6
    vmulsd  (%r8,%r10,8), %xmm6, %xmm6 # alpha * A[i][k]
    vmulsd  (%rcx), %xmm6, %xmm6       # * B[k][j]
    vaddsd  %xmm6, %xmm2, %xmm2
    add     %r12, %rcx
    inc     %r10
    cmp     %rdx, %r10
    jb      .LkC

    vmovsd  %xmm2, (%rbx,%r11,8)
    inc     %r11
    jmp     .LpC

.Lrowend:
    add     %r12, %rbx                 # next row of C
    add     %r13, %r8                  # next row of A
    dec     %rdi
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
