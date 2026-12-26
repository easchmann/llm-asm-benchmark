    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: m=rdi  n=rsi  A=rdx  x=rcx  y=r8  tmp=r9
#
# Register usage in body:
#   rdi : row counter (m down to 0)
#   rsi : n (preserved)
#   rdx : pointer to current row of A, advances by 8*n bytes per row
#   rcx : pointer to x
#   r8  : pointer to y
#   r9  : pointer to tmp[i], advances by 8 per row
#   r10 : column index j
#   r11 : n & -4 (end of vector part)
#   rax : row stride in bytes (8*n)
#   ymm0: scalar accumulator / dot product
#   ymm1, ymm2: temporaries
#   ymm3: broadcast tmp[i]
#   ymm4: zero

atax:
    # r11 = n rounded down to a multiple of 4
    movq    %rsi, %r11
    andq    $-4, %r11

    # rax = 8*n (row stride for A)
    movq    %rsi, %rax
    shlq    $3, %rax

    # ymm4 = 0.0 (x4)
    vpxor   %ymm4, %ymm4, %ymm4

    # ---- clear y ----
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_tail
    vmovupd %ymm4, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_tail:
    cmpq    %rsi, %r10
    jae     .Lclear_done
    vmovsd  %xmm4, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_tail
.Lclear_done:

    # ---- row loop: for each i in [0, m) ----
.Lrow:
    # tmp[i] = sum_j A[i][j] * x[j]  (dot product)

    # vector part: 4 partial sums in ymm0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_merge
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_merge:
    # reduce the 4 lanes to one scalar in ymm0[63:0]
    vhaddpd %ymm0, %ymm0, %ymm0     # lanes: a0+a1, a2+a3, ...
    vhaddpd %xmm0, %xmm0, %xmm0     # low = total sum

    # scalar tail: j from r11 to n
    movq    %r11, %r10
.Ldot_scal:
    cmpq    %rsi, %r10
    jae     .Ldot_store
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scal

.Ldot_store:
    # tmp[i] = s
    vmovsd  %xmm0, (%r9)

    # broadcast s into ymm3
    vbroadcastsd %xmm0, %ymm3

    # ---- y[j] += A[i][j] * s ----

    # vector part
    xorl    %r10d, %r10d
.Ly_vec:
    cmpq    %r11, %r10
    jae     .Ly_tail
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vec

    # scalar tail
.Ly_tail:
    movq    %r11, %r10
.Ly_scal:
    cmpq    %rsi, %r10
    jae     .Ly_next
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    jmp     .Ly_scal

.Ly_next:
    addq    %rax, %rdx              # advance to next row of A
    addq    $8, %r9                 # advance to tmp[i+1]
    decq    %rdi
    jne     .Lrow

    vzeroupper
    ret

    .size atax, .-atax
