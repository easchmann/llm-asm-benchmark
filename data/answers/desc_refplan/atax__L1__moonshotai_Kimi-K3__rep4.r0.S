# atax: y = A^T (A x) computed as tmp = A x, then y = A^T tmp
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# System V arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register usage inside:
#   rdx = pointer to current row of A (advances by 8*n per row)
#   rdi = rows remaining (counts down from m)
#   r9  = pointer to tmp[i] (advances by 8 per row)
#   r10 = column index j
#   r11 = n & -4  (number of columns handled by the 4-wide vector loops)
# All registers used are caller-saved; no stack frame is needed.

    .text
    .globl atax
    .type atax, @function
atax:
    movq %rsi, %r11
    andq $-4, %r11                # r11 = n rounded down to a multiple of 4

    # ---- y[j] = 0 for all j ----
    vxorpd %ymm0, %ymm0, %ymm0    # zero vector (xmm0 low lane is also zero)
    xorl %r10d, %r10d             # j = 0
.Lclear_vec_test:
    cmpq %r11, %r10
    jge .Lclear_scalar_test
    vmovupd %ymm0, (%r8,%r10,8)   # y[j..j+3] = 0
    addq $4, %r10
    jmp .Lclear_vec_test
.Lclear_scalar_test:
    cmpq %rsi, %r10
    jge .Lrows_test
    vmovsd %xmm0, (%r8,%r10,8)    # y[j] = 0
    addq $1, %r10
    jmp .Lclear_scalar_test

    # ---- main loop over rows ----
.Lrows_test:
    testq %rdi, %rdi
    jle .Ldone
.Lrow_loop:
    # (a) s = dot(A[i][:], x)
    vxorpd %ymm0, %ymm0, %ymm0    # four partial sums
    xorl %r10d, %r10d             # j = 0
.Ldot_vec_test:
    cmpq %r11, %r10
    jge .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1  # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm2  # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r10
    jmp .Ldot_vec_test
.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1 # fold lane pair (2,3) into (0,1)
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1 # fold lane 1 into lane 0
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = scalar s
.Ldot_scalar_test:
    cmpq %rsi, %r10
    jge .Ldot_done
    vmovsd (%rdx,%r10,8), %xmm1   # A[i][j]
    vmulsd (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0    # s += A[i][j]*x[j]
    addq $1, %r10
    jmp .Ldot_scalar_test
.Ldot_done:
    vmovsd %xmm0, (%r9)           # tmp[i] = s
    vbroadcastsd (%r9), %ymm3     # four copies of s

    # (b) y[j] += A[i][j] * s for all j
    xorl %r10d, %r10d             # j = 0
.Lupd_vec_test:
    cmpq %r11, %r10
    jge .Lupd_scalar_test
    vmovupd (%rdx,%r10,8), %ymm1  # A[i][j..j+3]
    vmulpd %ymm3, %ymm1, %ymm1    # * s
    vmovupd (%r8,%r10,8), %ymm2   # y[j..j+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)   # store y[j..j+3]
    addq $4, %r10
    jmp .Lupd_vec_test
.Lupd_scalar_test:
    cmpq %rsi, %r10
    jge .Lrow_next
    vmovsd (%rdx,%r10,8), %xmm1   # A[i][j]
    vmulsd %xmm0, %xmm1, %xmm1    # * s (xmm0 still holds s)
    vmovsd (%r8,%r10,8), %xmm2    # y[j]
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%r10,8)    # store y[j]
    addq $1, %r10
    jmp .Lupd_scalar_test

.Lrow_next:
    leaq (%rdx,%rsi,8), %rdx      # advance to next row of A
    addq $8, %r9                  # advance to tmp[i+1]
    decq %rdi
    jg .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
