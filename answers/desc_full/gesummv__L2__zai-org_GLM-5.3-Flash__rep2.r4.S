# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Computes: y = alpha*A*x + beta*B*x, with A and B row-major n x n,
# so A[i][j] lives at A[i*n + j].  tmp receives the intermediate
# vector A*x (its final contents are not checked).
#
# Strategy: one outer iteration per output element i.  The row dot
# products for A and for B are accumulated simultaneously with
# 4-wide accumulators; then
#     tmp[i] = dotA,   y[i] = alpha*dotA + beta*dotB.
#
# System V entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Internal register map:
#   r12 = current A row pointer (advances 8*n bytes per row)
#   rbx = current B row pointer (advances 8*n bytes per row)
#   r13 = tmp write pointer   (advances 8 bytes per row)
#   r14 = x base pointer      (constant)
#   r15 = rows remaining
#   rbp = y write pointer     (advances 8 bytes per row)
#   rdi = n (kept constant)
#   r10 = x pointer reset each row, rax = elements remaining in row
#   ymm0/ymm1 = dotA accumulators (row chunks 0..3 and 4..7)
#   ymm2/ymm3 = dotB accumulators
#   ymm4/ymm5 = temporaries
#   xmm10 = alpha, xmm11 = beta

    .text
    .globl  gesummv
    .type   gesummv, @function

    .p2align 4
gesummv:
    vmovapd %xmm0, %xmm10              # xmm10 = alpha
    vmovapd %xmm1, %xmm11              # xmm11 = beta

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15                 # r15 = rows remaining = n
    movq    %rsi, %r12                 # r12 = A row pointer
    movq    %rdx, %rbx                 # rbx = B row pointer
    movq    %rcx, %r13                 # r13 = tmp pointer
    movq    %r8,  %r14                 # r14 = x base
    movq    %r9,  %rbp                 # rbp = y pointer
    # %rdi never written again: keeps n for the per-row element counts

.Lrow:
    # ---- zero the four accumulators ----
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r14, %r10                 # r10 = x pointer for this row
    movq    %rdi, %rax                 # rax = elements remaining = n

    # ---- main vector loop: 8 doubles per iteration ----
.Lv8:
    cmpq    $8, %rax
    jb      .Lv4

    vmovupd (%r10), %ymm4              # x[k..k+3]
    vmovupd (%r12), %ymm5              # A row chunk
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd (%rbx), %ymm5              # B row chunk
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 32(%r10), %ymm4            # x[k+4..k+7]
    vmovupd 32(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 32(%rbx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $64, %r10
    addq    $64, %r12
    addq    $64, %rbx
    subq    $8, %rax
    jmp     .Lv8

    # ---- 4 doubles per iteration ----
.Lv4:
    cmpq    $4, %rax
    jb      .Lrem

    vmovupd (%r10), %ymm4
    vmovupd (%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd (%rbx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $32, %r10
    addq    $32, %r12
    addq    $32, %rbx
    subq    $4, %rax
    jmp     .Lv4

    # ---- scalar remainder: fewer than 4 elements left ----
.Lrem:
    testq   %rax, %rax
    je      .Lred
.Lsc:
    vmovsd  (%r10), %xmm4              # x[j]
    vmovsd  (%r12), %xmm5              # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%rbx), %xmm5              # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    addq    $8, %r10
    addq    $8, %r12
    addq    $8, %rbx
    subq    $1, %rax
    jne     .Lsc

    # ---- horizontal reduction ----
.Lred:
    # dotA = sum of the 4 lanes of ymm0 + the 4 lanes of ymm1
    vextractf128 $1, %ymm0, %xmm4      # (a2, a3)
    vaddpd  %xmm4, %xmm0, %xmm0        # (a0+a2, a1+a3)
    vextractf128 $1, %ymm1, %xmm4      # chunk-2 accumulator
    vaddpd  %xmm4, %xmm1, %xmm1        # (a4+a6, a5+a7)
    vaddpd  %xmm1, %xmm0, %xmm0        # both lanes now hold the full sum
    vpermilpd $1, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0        # xmm0 = dotA

    # dotB = sum of the 4 lanes of ymm2 + the 4 lanes of ymm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2        # xmm2 = dotB

    # ---- tmp[i] = dotA ; y[i] = alpha*dotA + beta*dotB ----
    vmovsd  %xmm0, (%r13)
    addq    $8, %r13
    vmulsd  %xmm10, %xmm0, %xmm0       # alpha * dotA
    vmulsd  %xmm11, %xmm2, %xmm2       # beta  * dotB
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)
    addq    $8, %rbp

    # r12/rbx have advanced by exactly 8*n bytes this row -> next row
    subq    $1, %r15
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
