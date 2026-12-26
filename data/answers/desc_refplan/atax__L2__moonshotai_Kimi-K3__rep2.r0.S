    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   rdi = m          (counts remaining rows down to 0)
#   rsi = n          (8*n is the row stride in bytes)
#   rdx = A          (advances to the current row A + 8*n*i)
#   rcx = x
#   r8  = y
#   r9  = tmp        (advances to tmp[i])
#   r10 = column index j
#   r11 = n & -4     (end of the 4-wide vector part)
#
# Computes y = A^T (A x).  Only caller-saved registers are used.

atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to a multiple of 4

    # ---- clear y (initial contents undefined) ----
    xorl    %r10d, %r10d            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)     # y[j..j+3] = 0
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8,%r10,8)     # y[j] = 0
    addq    $1, %r10
    jmp     .Lclear_scalar

    # ---- row loop: rdi rows remaining, rdx = &A[i][0], r9 = &tmp[i] ----
.Lrow_loop:
    # dot product s = sum_j A[i][j] * x[j], 4 partial sums in ymm0
    xorl    %r10d, %r10d            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_hsum
    vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1   # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_hsum:
    # fold the four lanes of ymm0 into xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [l0+l2, l1+l3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 lane 0 = l1+l3
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 lane 0 = s
.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_store
    vmovsd  (%rdx,%r10,8), %xmm1    # A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Ldot_scalar
.Ldot_store:
    vmovsd  %xmm0, (%r9)            # tmp[i] = s

    # y[j] += A[i][j] * s for all j
    vbroadcastsd (%r9), %ymm2       # ymm2 = [s, s, s, s]
    xorl    %r10d, %r10d            # j = 0
.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_scalar
    vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # * s
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1    # + y[j..j+3]
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm1    # A[i][j]
    vmulsd  %xmm2, %xmm1, %xmm1     # * s (xmm2 = low lane of the broadcast)
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1    # + y[j]
    vmovsd  %xmm1, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_scalar
.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx     # advance to next row of A
    addq    $8, %r9                 # advance to tmp[i+1]
    subq    $1, %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
