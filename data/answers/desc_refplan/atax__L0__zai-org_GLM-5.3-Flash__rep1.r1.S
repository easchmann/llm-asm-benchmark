    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# System V: m=rdi  n=rsi  A=rdx  x=rcx  y=r8  tmp=r9
#
# Register usage:
#   rdi : row counter (m down to 0)
#   rsi : n (preserved)
#   rdx : pointer to current row of A, advances by 8*n bytes per row
#   rcx : pointer to x
#   r8  : pointer to y
#   r9  : pointer to tmp[i], advances by 8 per row
#   r10 : column index j
#   r11 : n & -4 (end of the vector part)
#   rax : row stride in bytes (8*n)
#   ymm0: dot product accumulator (4 lanes)
#   ymm1, ymm2: temporaries
#   ymm3: (s,s,s,s) splat of tmp[i]
#   ymm4: zeros
atax:
    # r11 = n rounded down to a multiple of 4
    movq    %rsi, %r11
    andq    $-4, %r11

    # rax = 8*n (byte stride of one row of A)
    movq    %rsi, %rax
    shlq    $3, %rax

    # ymm4 = 0.0 x4
    vpxor   %ymm4, %ymm4, %ymm4

    # ---- clear y (initial contents undefined) ----
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_tail
    vmovupd %ymm4, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_tail:
    cmpq    %rsi, %r10
    jae     .Lrow
    vmovsd  %xmm4, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lclear_tail

    # ---- row loop: for each i in [0, m) ----
.Lrow:
    # tmp[i] = sum_j A[i][j] * x[j]

    # vector part: 4 partial sums in ymm0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 += ymm2
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_reduce:
    # reduce the 4 lanes to a scalar in xmm1[63:0]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (a2, a3)
    vaddpd    %xmm0, %xmm1, %xmm1   # xmm1 = (a0+a2, a1+a3)
    vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = (a1+a3, a1+a3)
    vaddsd    %xmm2, %xmm1, %xmm1   # xmm1  = (a0+a2)+(a1+a3)

    # scalar tail: j from r11 to n-1
    movq    %r11, %r10
.Ldot_tail:
    cmpq    %rsi, %r10
    jae     .Ldot_store
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_tail

.Ldot_store:
    # tmp[i] = s
    vmovsd  %xmm1, (%r9)

    # ymm3 = (s,s,s,s), splatted from tmp[i] in memory (plain AVX form)
    vbroadcastsd (%r9), %ymm3

    # ---- y[j] += A[i][j] * s ----

    # vector part
    xorl    %r10d, %r10d
.Ly_vec:
    cmpq    %r11, %r10
    jae     .Ly_tail
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1     # ymm1 = A[i][j..j+3] * s
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2     # ymm2 = y[j..j+3] + ymm1
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vec

    # scalar tail
.Ly_tail:
    movq    %r11, %r10
.Ly_scal:
    cmpq    %rsi, %r10
    jae     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1     # xmm1 = A[i][j] * s
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2     # xmm2 = y[j] + xmm1
    vmovsd  %xmm2, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Ly_scal

.Lrow_next:
    addq    %rax, %rdx              # advance to next row of A
    addq    $8, %r9                 # advance to tmp[i+1]
    decq    %rdi
    jne     .Lrow

    vzeroupper
    ret

    .size atax, .-atax
