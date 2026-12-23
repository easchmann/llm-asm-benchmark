# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1 += A y_1 ; x2 += A^T y_2, one fused sweep over A:
#   for i in 0..n-1:
#     x1[i] += sum_j A[i][j]*y1[j]
#     x2[j] += A[i][j]*y2[i]   for all j   (row-wise visit => column-update)
#
# GNU as, AT&T syntax, System V AMD64. Uses AVX/AVX2 (and 256-bit integer-free
# forms only); no FMA, no AVX-512, no calls.

    .text
    .p2align 4
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- incoming: rdi=n rsi=x1 rdx=x2 rcx=y_1 r8=y_2 r9=A ----
    movq    %r9,  %rbx          # rbx = A, current row pointer
    movq    %rcx, %rbp          # rbp = y_1 base (fixed)
    movq    %rdx, %r14          # r14 = x2, current row pointer

    movq    %rdi, %r12          # r12 = row counter i (counts down from n)
    movq    %rdi, %r15
    andq    $-4,  %r15
    shlq    $3,   %r15          # r15 = (n & ~3) * 8 : vector-loop byte bound
    shlq    $3,   %rdi          # rdi = n * 8        : scalar-tail byte bound
    movq    %rdi, %rdx          # rdx = row stride in bytes = 8n

.Louter:                        # ---- row i ----
    # y2i <- y_2[i], broadcast
    vmovsd  (%r8),  %xmm4
    addq    $8,   %r8
    vbroadcastsd %xmm4, %ymm4

    vxorpd  %ymm3, %ymm3, %ymm3 # dot accumulator for x1[i]
    vpxor   %xmm6, %xmm6, %xmm6 # tail dot accumulator (kept separate so the
                                # vector lanes 2,3 of ymm3 are not destroyed
                                # by scalar writes into the low lane)
    xorq    %r13, %r13          # r13 = byte offset 8*j into current row

    # ---- main vector loop: j in steps of 4 doubles ----
.Lvloop:
    cmpq    %r15, %r13
    jae     .Ltail
    vmovupd (%rbx,%r13), %ymm0  # a     = A[i][j..j+3]
    vmovupd (%rbp,%r13), %ymm1  # y1j   = y_1[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3 # acc  += a*y1j
    vmovupd (%r14,%r13), %ymm5  # x2j   = x2[j..j+3]
    vmulpd  %ymm0, %ymm4, %ymm6 # a*y2[i]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%r13)  # x2[j..j+3] += a*y2[i]
    addq    $32,  %r13
    jmp     .Lvloop

    # ---- scalar tail: remaining (n mod 4) elements ----
.Ltail:
    cmpq    %rdi,  %r13
    jae     .Lrowend
    vmovsd  (%rbx,%r13), %xmm0  # a
    vmovsd  (%rbp,%r13), %xmm1  # y1[j]
    vmulsd  %xmm0, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6 # tail_acc += a*y1[j]
    vmovsd  (%r14,%r13), %xmm5  # x2[j]
    vmulsd  %xmm0, %xmm4, %xmm2 # a*y2[i]
    vaddsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r13)  # x2[j] += a*y2[i]
    addq    $8,   %r13
    jmp     .Ltail

    # ---- horizontal sum of the dot product, update x1[i] ----
.Lrowend:
    vextractf128 $1, %ymm3, %xmm1   # high pair of vector accumulator
    vaddpd  %xmm1, %xmm3, %xmm0     # lane0 = a+c, lane1 = b+d
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = a+b+c+d
    vaddsd  %xmm6, %xmm0, %xmm0     # include scalar tail contribution
    vmovsd  (%rsi), %xmm1           # x1[i] (input value)
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)           # x1[i] += dot product
    addq    $8,   %rsi

    addq    %rdx, %rbx              # next row of A
    addq    %rdx, %r14              # next row of x2
    decq    %r12
    jne     .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mvt, .-mvt
