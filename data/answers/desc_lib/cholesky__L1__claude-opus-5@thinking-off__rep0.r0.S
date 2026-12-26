    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n, rsi = A
#
# Register plan (outer loop over j):
#   rdi = n
#   rsi = A
#   r8  = j
#   r9  = &A[j][0]   (row j base)   = A + j*n*8
#   r10 = i
#   r11 = &A[i][0]   (row i base)
#   rcx = n*8 (row stride in bytes)
cholesky:
    testq   %rdi, %rdi
    jle     .Lok                     # n <= 0 -> nothing to do (spec: n >= 1)

    movq    %rdi, %rcx
    shlq    $3, %rcx                 # rcx = n*8

    xorq    %r8, %r8                 # j = 0
    movq    %rsi, %r9                # &A[0][0]

.Louter:
    # ---- compute d = A[j][j] - sum_{k<j} A[j][k]^2 ----
    # dot of row j with itself over k in [0, j)
    movq    %r9, %rax                # p = &A[j][0]
    movq    %r8, %rdx                # count = j
    vxorpd  %xmm0, %xmm0, %xmm0      # scalar acc
    vxorpd  %ymm1, %ymm1, %ymm1      # vector acc

    cmpq    $4, %rdx
    jb      .Ld_tail
.Ld_vec:
    vmovupd (%rax), %ymm2
    vfmaddskip:
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Ld_vec

.Ld_tail:
    testq   %rdx, %rdx
    je      .Ld_reduce
.Ld_tail_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    decq    %rdx
    jne     .Ld_tail_loop

.Ld_reduce:
    # horizontal add ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = sum

    # d = A[j][j] - sum
    movq    %r8, %rdx
    shlq    $3, %rdx                 # j*8
    vmovsd  (%r9,%rdx), %xmm3        # A[j][j]
    vsubsd  %xmm0, %xmm3, %xmm3      # d

    # if (!(d > 0)) return j+1
    vxorpd  %xmm4, %xmm4, %xmm4
    vcomisd %xmm4, %xmm3             # compare d with 0.0
    jbe     .Lfail                   # also taken if unordered (NaN)

    vsqrtsd %xmm3, %xmm3, %xmm3      # L = sqrt(d)
    vmovsd  %xmm3, (%r9,%rdx)        # A[j][j] = L

    # reciprocal not used (need exact division semantics) -> keep L in xmm3

    # ---- rows i = j+1 .. n-1 ----
    leaq    1(%r8), %r10             # i = j+1
    cmpq    %rdi, %r10
    jae     .Lnext_j

    movq    %r9, %r11
    addq    %rcx, %r11               # &A[j+1][0]

.Lrow:
    # dot = sum_{k<j} A[i][k]*A[j][k]
    movq    %r11, %rax               # p = &A[i][0]
    movq    %r9, %rsi                # q = &A[j][0]   (rsi reused; A base re-derived later)
    movq    %r8, %rdx                # count = j
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmpq    $4, %rdx
    jb      .Lr_tail
.Lr_vec:
    vmovupd (%rax), %ymm2
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    addq    $32, %rsi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lr_vec

.Lr_tail:
    testq   %rdx, %rdx
    je      .Lr_reduce
.Lr_tail_loop:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rdx
    jne     .Lr_tail_loop

.Lr_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %r8, %rdx
    shlq    $3, %rdx                 # j*8
    vmovsd  (%r11,%rdx), %xmm2       # A[i][j]
    vsubsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm3, %xmm2, %xmm2      # / L
    vmovsd  %xmm2, (%r11,%rdx)

    addq    %rcx, %r11               # next row
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

.Lnext_j:
    addq    %rcx, %r9                # &A[j+1][0]
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter

.Lok:
    xorl    %eax, %eax
    vzeroupper
    ret

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
