    .text
    .globl  mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   rdi = n
#   rsi = x1          (input/output)
#   rdx = x2          (input/output)
#   rcx = y_1
#   r8  = y_2
#   r9  = A (row-major n x n)
#
# Computes  x1 += A * y_1   and   x2 += A^T * y_2.

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13
    andq    $-4, %r13               # r13 = n & ~3   (4-wide bound)
    movq    %rdi, %r12
    andq    $-16, %r12              # r12 = n & ~15  (16-wide bound)
    leaq    (,%rdi,8), %r14         # r14 = row stride in bytes (8*n)

# ------------------------------------------------------------------
# Part 1: x1[i] += sum_j A[i][j] * y_1[j]      (one row at a time)
# ------------------------------------------------------------------
    xorl    %r10d, %r10d            # i = 0
    movq    %r9, %r11               # r11 = &A[i][0]

.Lp1_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax              # j = 0

    # main loop: 16 doubles per iteration, 4 accumulators
.Lp1_16:
    cmpq    %r12, %rax
    jae     .Lp1_reduce
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r11,%rax,8), %ymm6
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    jmp     .Lp1_16

.Lp1_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # 4 doubles per iteration
.Lp1_4:
    cmpq    %r13, %rax
    jae     .Lp1_hsum
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lp1_4

    # horizontal sum of ymm0 -> xmm0 (low)
.Lp1_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail
.Lp1_scalar:
    cmpq    %rdi, %rax
    jae     .Lp1_store
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lp1_scalar

.Lp1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0   # add initial x1[i]
    vmovsd  %xmm0, (%rsi,%r10,8)
    incq    %r10
    addq    %r14, %r11
    cmpq    %rdi, %r10
    jb      .Lp1_row

# ------------------------------------------------------------------
# Part 2: x2[j] += sum_i A[i][j] * y_2[i]
#   Process 4 columns of x2 per block; sweep down the rows of A.
# ------------------------------------------------------------------
    leaq    (%r14,%r14), %r15       # r15 = 2 rows (bytes)
    leaq    (%r15,%r14), %rbx       # rbx = 3 rows (bytes)
    xorl    %eax, %eax              # jb = 0

.Lp2_block:
    cmpq    %r13, %rax
    jae     .Lp2_tail
    vmovupd (%rdx,%rax,8), %ymm0    # acc = x2[jb..jb+3]
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    leaq    (%r9,%rax,8), %r11      # r11 = &A[0][jb]
    xorl    %r10d, %r10d            # i = 0

    # 4 rows per iteration, 4 accumulators
.Lp2_i4:
    cmpq    %r13, %r10
    jae     .Lp2_ireduce
    vbroadcastsd (%r8,%r10,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vbroadcastsd 8(%r8,%r10,8), %ymm5
    vmulpd  (%r11,%r14), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vbroadcastsd 16(%r8,%r10,8), %ymm6
    vmulpd  (%r11,%r15), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vbroadcastsd 24(%r8,%r10,8), %ymm7
    vmulpd  (%r11,%rbx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    leaq    (%r11,%r15,2), %r11     # advance 4 rows
    addq    $4, %r10
    jmp     .Lp2_i4

.Lp2_ireduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # remaining rows
.Lp2_i1:
    cmpq    %rdi, %r10
    jae     .Lp2_bstore
    vbroadcastsd (%r8,%r10,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    %r14, %r11
    incq    %r10
    jmp     .Lp2_i1

.Lp2_bstore:
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_block

    # scalar leftover columns (at most 3)
.Lp2_tail:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rdx,%rax,8), %xmm0    # acc = x2[j]
    leaq    (%r9,%rax,8), %r11      # r11 = &A[0][j]
    xorl    %r10d, %r10d            # i = 0

.Lp2_ti:
    cmpq    %rdi, %r10
    jae     .Lp2_tstore
    vmovsd  (%r8,%r10,8), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r14, %r11
    incq    %r10
    jmp     .Lp2_ti

.Lp2_tstore:
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lp2_tail

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
