# long cholesky(long n, double *A)
#
# rdi = n, rsi = A
# Returns 0 on success, or j+1 if the matrix is not positive definite
# at column j.

.globl cholesky
.text

cholesky:
    # rdi = n, rsi = A
    testq   %rdi, %rdi
    jle     .Lreturn0

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = A

    xorq    %r8, %r8            # r8 = j, loop counter

.Lcol_loop:
    cmpq    %r15, %r8           # if j >= n, done
    jge     .Lreturn0

    # Compute d = A[j*n+j] minus sum of squares of A[j][k] for k=0..j-1
    movq    %r8, %r9            # r9 = j
    imulq   %r15, %r9           # r9 = j*n
    leaq    (%r14,%r9,8), %r10  # r10 = address of row j base

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    xorq    %rcx, %rcx          # k = 0

    # vectorized sum of squares over k=0..j-1
.Lsq_loop_vec:
    movq    %r8, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lsq_loop_scalar
    vmovupd (%r10,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lsq_loop_vec

.Lsq_loop_scalar:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # now scalar loop for remainder
.Lsq_scalar_loop:
    cmpq    %r8, %rcx
    jge     .Lsq_done
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lsq_scalar_loop

.Lsq_done:
    # d = A[j][j] minus sum
    vmovsd  (%r10,%r8,8), %xmm2   # A[j][j]
    vsubsd  %xmm0, %xmm2, %xmm2   # xmm2 = d

    # if not d > 0, return j+1
    vxorpd  %xmm3, %xmm3, %xmm3
    vcomisd %xmm3, %xmm2
    jbe     .Lfail

    vsqrtsd %xmm2, %xmm2, %xmm2   # xmm2 = sqrt(d)
    vmovsd  %xmm2, (%r10,%r8,8)   # A[j][j] = sqrt(d)

    # keep A[j][j] value in xmm2 for the inner loop
    # Now for each row i from j+1 to n-1:
    #   A[i][j] = (A[i][j] minus sum_{k=0}^{j-1} A[i][k]*A[j][k]) divided by A[j][j]

    movq    %r8, %r11
    incq    %r11                 # r11 = i = j+1

.Lrow_loop:
    cmpq    %r15, %r11
    jge     .Lnext_col

    movq    %r11, %r9
    imulq   %r15, %r9
    leaq    (%r14,%r9,8), %r12   # r12 = address of row i base

    vxorpd  %ymm4, %ymm4, %ymm4  # accumulator
    xorq    %rcx, %rcx

.Ldot_loop_vec:
    movq    %r8, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Ldot_loop_scalar_prep
    vmovupd (%r12,%rcx,8), %ymm5
    vmovupd (%r10,%rcx,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Ldot_loop_vec

.Ldot_loop_scalar_prep:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

.Ldot_scalar_loop:
    cmpq    %r8, %rcx
    jge     .Ldot_done
    vmovsd  (%r12,%rcx,8), %xmm5
    vmovsd  (%r10,%rcx,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rcx
    jmp     .Ldot_scalar_loop

.Ldot_done:
    vmovsd  (%r12,%r8,8), %xmm5  # A[i][j]
    vsubsd  %xmm4, %xmm5, %xmm5  # A[i][j] minus sum
    vdivsd  %xmm2, %xmm5, %xmm5  # divide by A[j][j]
    vmovsd  %xmm5, (%r12,%r8,8)  # store back

    incq    %r11
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r8
    jmp     .Lcol_loop

.Lfail:
    movq    %r8, %rax
    incq    %rax
    ret

.Lreturn0:
    xorq    %rax, %rax
    ret
