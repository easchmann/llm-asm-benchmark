    .text
    .globl atax
    .type  atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   rdi = m          (counts down to 0 in the row loop)
#   rsi = n
#   rdx = A          (advances by 8*n bytes per row -> current row base)
#   rcx = x
#   r8  = y
#   r9  = tmp        (advances by 8 bytes per row -> &tmp[i])
#   rax = 8*n        (row stride in bytes)
#   r10 = j          (column index)
#   r11 = n & -4     (end of the 4-wide vector part)
#
# Computes y = A^T (A x).  All loads/stores are unaligned; only
# caller-saved registers are used, so nothing is saved or restored.

atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to a multiple of 4
    leaq    (,%rsi,8), %rax         # rax = row stride = 8*n bytes

    vxorpd  %ymm5, %ymm5, %ymm5     # zero vector

    # ---------------- clear y (initial contents undefined) ---------------
    xorq    %r10, %r10              # j = 0
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_scalar
    vmovupd %ymm5, (%r8,%r10,8)     # y[j..j+3] = 0
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %r10
    jae     .Lrow_test
    vmovsd  %xmm5, (%r8,%r10,8)     # y[j] = 0
    addq    $1, %r10
    jmp     .Lclear_scalar

    # ------------------------- row loop ----------------------------------
.Lrow_test:
    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    # (a) s = dot(A[i,:], x)
    vxorpd  %ymm1, %ymm1, %ymm1     # 4 partial sums
    xorq    %r10, %r10              # j = 0
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_hsum
    vmovupd (%rdx,%r10,8), %ymm2    # A[i][j..j+3]
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2   # add upper 128 bits into lower
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2   # add the two remaining lanes
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = scalar sum
.Ldot_scalar:
    cmpq    %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2    # A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm1, (%r9)            # tmp[i] = s

    # (b) y[j] += A[i][j] * s for all j
    vbroadcastsd (%r9), %ymm3       # s in all four lanes
    xorq    %r10, %r10              # j = 0
.Lupd_vec:
    cmpq    %r11, %r10
    jae     .Lupd_scalar
    vmovupd (%rdx,%r10,8), %ymm4    # A[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4     # * s
    vaddpd  (%r8,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%r10,8)     # y[j..j+3] += ...
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_scalar:
    cmpq    %rsi, %r10
    jae     .Lupd_done
    vmovsd  (%rdx,%r10,8), %xmm4    # A[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4     # * s (scalar sum still in xmm1)
    vaddsd  (%r8,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%r10,8)     # y[j] += ...
    addq    $1, %r10
    jmp     .Lupd_scalar
.Lupd_done:
    addq    %rax, %rdx              # next row of A
    addq    $8, %r9                 # next tmp element
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
