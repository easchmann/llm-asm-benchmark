# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C (n x n) += alpha * A * A^T  (lower triangle incl. diagonal only);
# A is n x m, row-major.  System V AMD64, GNU as, AT&T syntax.
# Uses AVX (256-bit), no AVX-512, no FMA, no calls.

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r15          # r15 = C (current row base)
    movq    %rcx, %rbx          # rbx = A

    movq    %r14, %rbp
    shlq    $3, %rbp            # rbp = n * 8  (C row stride in bytes)
    movq    %r13, %r12
    shlq    $3, %r12            # r12 = m * 8  (A row stride in bytes)

    vbroadcastsd %xmm0, %ymm10 # ymm10 = alpha (low lane = scalar alpha)
    vbroadcastsd %xmm1, %ymm11 # ymm11 = beta  (low lane = scalar beta)

    xorl    %r8d, %r8d          # r8 = i
.Li_loop:
    leaq    1(%r8), %r9         # r9 = number of j's for this row: i+1
    movq    %rbx, %rsi          # rsi = pointer to A row j (starts at A)
    movq    %r15, %r11          # r11 = pointer to C element (i, j)

.Lj_loop:
    # r10 = pointer to A row i
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movq    %rax, %r10
    movq    %rsi, %rcx          # rcx = pointer to A row j (k loop copy)

    # loop trip counts
    movq    %r13, %rdx
    shrq    $4, %rdx            # rdx = m / 16  (4 x 256-bit chunks per iter)
    movq    %r13, %rax
    andq    $15, %rax
    shrq    $2, %rax            # rax = (m % 16) / 4  (single chunk iters)
    movq    %r13, %rdi
    andq    $3, %rdi            # rdi = m % 4         (scalar tail)

    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3
    vxorps  %ymm5, %ymm5, %ymm5     # carry accumulator for stray 4-chunks

    testq   %rdx, %rdx
    je      .Lchunk
.Lmain16:
    vmovupd (%r10), %ymm13
    vmovupd (%rcx),  %ymm14
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm0, %ymm0

    vmovupd 32(%r10), %ymm13
    vmovupd 32(%rcx),  %ymm14
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm1, %ymm1

    vmovupd 64(%r10), %ymm13
    vmovupd 64(%rcx),  %ymm14
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm2, %ymm2

    vmovupd 96(%r10), %ymm13
    vmovupd 96(%rcx),  %ymm14
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3

    addq    $128, %r10
    addq    $128, %rcx
    decq    %rdx
    jnz     .Lmain16

.Lchunk:
    testq   %rax, %rax
    je      .Ltail
.Lchunk4:
    vmovupd (%r10), %ymm13
    vmovupd (%rcx),  %ymm14
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm5, %ymm5
    addq    $32, %r10
    addq    $32, %rcx
    decq    %rax
    jnz     .Lchunk4

.Ltail:
    vxorps  %xmm7, %xmm7, %xmm7      # scalar tail accumulator
    testq   %rdi, %rdi
    je      .Lreduce
.Ltail_loop:
    vmovsd  (%r10), %xmm13
    vmovsd  (%rcx),  %xmm14
    vmulsd  %xmm13, %xmm14, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    addq    $8, %r10
    addq    $8, %rcx
    decq    %rdi
    jnz     .Ltail_loop

.Lreduce:
    # horizontal sum of accumulators -> dot product in xmm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm5      # xmm5 = dot(row_i, row_j)

    # C[i][j] = alpha * dot + beta * C[i][j]
    vmovsd  (%r11), %xmm6
    vmulsd  %xmm11, %xmm6, %xmm6     # beta * C
    vmulsd  %xmm10, %xmm5, %xmm5     # alpha * dot
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11)

    addq    %r12, %rsi               # next A row
    addq    $8, %r11                 # next C element in this row
    decq    %r9
    jnz     .Lj_loop

    addq    %rbp, %r15               # next C row start
    incq    %r8
    cmpq    %r14, %r8
    jb      .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   syrk, .-syrk
