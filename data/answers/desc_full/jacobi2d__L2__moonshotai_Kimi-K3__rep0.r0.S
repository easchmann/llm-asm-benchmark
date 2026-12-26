# jacobi2d: tsteps steps of a 5-point Jacobi stencil on n x n double matrices.
#
#   void jacobi2d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
#
# Each step:
#   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
# for 1 <= i,j <= n-2.  Border elements are never written.
#
# Register use:
#   r12 = tsteps          r13 = n
#   r14 = A               r15 = B
#   rbx = 8*n (row bytes) rbp = n-5 (max j for a full 4-wide vector)
#   rcx = n-2 (last interior index)
#   r8  = i               r9  = j
#   rax = temp (row byte offset)
#   r11 = &src[i][0]      r10 = &src[i+1][0] (down)
#   rsi = &src[i-1][0] (up) rdi = &dst[i][0]
#   rdx = temp (8*j)
#   ymm3 = broadcast 0.2
#
# Additions are done in the C left-to-right order
# (((center + left) + right) + down) + up to match the reference expression.

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.Lpoint2:
    .double 0.2

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    movq    %r13, %rbx
    shlq    $3, %rbx            # rbx = 8*n
    leaq    -2(%r13), %rcx      # rcx = n-2
    leaq    -5(%r13), %rbp      # rbp = n-5

    vbroadcastsd .Lpoint2(%rip), %ymm3   # ymm3 = {0.2, 0.2, 0.2, 0.2}

.Ltstep:
    # ---------------- Pass 1: B <- 0.2 * stencil(A) ----------------
    movq    $1, %r8                 # i = 1
    cmpq    %rcx, %r8
    jg      .Lpass2
.Lrow1:
    movq    %r8, %rax
    imulq   %rbx, %rax              # rax = i*8*n
    leaq    (%r14,%rax), %r11       # r11 = &A[i][0]   (center)
    leaq    (%r11,%rbx), %r10       # r10 = &A[i+1][0] (down)
    movq    %r11, %rsi
    subq    %rbx, %rsi              # rsi = &A[i-1][0] (up)
    leaq    (%r15,%rax), %rdi       # rdi = &B[i][0]   (destination)

    movq    $1, %r9                 # j = 1
    cmpq    %rbp, %r9               # vector loop only if 1 <= n-5
    jg      .Lscalar1
.Lvec1:
    movq    %r9, %rdx
    shlq    $3, %rdx                # rdx = 8*j
    vmovupd (%r11,%rdx), %ymm0      # center
    vaddpd  -8(%r11,%rdx), %ymm0, %ymm0   # + left
    vaddpd  8(%r11,%rdx), %ymm0, %ymm0    # + right
    vaddpd  (%r10,%rdx), %ymm0, %ymm0     # + down (i+1)
    vaddpd  (%rsi,%rdx), %ymm0, %ymm0     # + up   (i-1)
    vmulpd  %ymm3, %ymm0, %ymm0           # * 0.2
    vmovupd %ymm0, (%rdi,%rdx)            # B[i][j..j+3]
    addq    $4, %r9
    cmpq    %rbp, %r9
    jle     .Lvec1
.Lscalar1:
    cmpq    %rcx, %r9               # remaining j <= n-2
    jg      .Lnextrow1
.Ls1:
    movq    %r9, %rdx
    shlq    $3, %rdx
    vmovsd  (%r11,%rdx), %xmm0      # center
    vaddsd  -8(%r11,%rdx), %xmm0, %xmm0   # + left
    vaddsd  8(%r11,%rdx), %xmm0, %xmm0    # + right
    vaddsd  (%r10,%rdx), %xmm0, %xmm0     # + down
    vaddsd  (%rsi,%rdx), %xmm0, %xmm0     # + up
    vmulsd  %xmm3, %xmm0, %xmm0           # * 0.2
    vmovsd  %xmm0, (%rdi,%rdx)            # B[i][j]
    incq    %r9
    cmpq    %rcx, %r9
    jle     .Ls1
.Lnextrow1:
    incq    %r8
    cmpq    %rcx, %r8
    jle     .Lrow1

.Lpass2:
    # ---------------- Pass 2: A <- 0.2 * stencil(B) ----------------
    movq    $1, %r8                 # i = 1
    cmpq    %rcx, %r8
    jg      .Lstepdone
.Lrow2:
    movq    %r8, %rax
    imulq   %rbx, %rax              # rax = i*8*n
    leaq    (%r15,%rax), %r11       # r11 = &B[i][0]   (center)
    leaq    (%r11,%rbx), %r10       # r10 = &B[i+1][0] (down)
    movq    %r11, %rsi
    subq    %rbx, %rsi              # rsi = &B[i-1][0] (up)
    leaq    (%r14,%rax), %rdi       # rdi = &A[i][0]   (destination)

    movq    $1, %r9                 # j = 1
    cmpq    %rbp, %r9
    jg      .Lscalar2
.Lvec2:
    movq    %r9, %rdx
    shlq    $3, %rdx
    vmovupd (%r11,%rdx), %ymm0      # center
    vaddpd  -8(%r11,%rdx), %ymm0, %ymm0   # + left
    vaddpd  8(%r11,%rdx), %ymm0, %ymm0    # + right
    vaddpd  (%r10,%rdx), %ymm0, %ymm0     # + down (i+1)
    vaddpd  (%rsi,%rdx), %ymm0, %ymm0     # + up   (i-1)
    vmulpd  %ymm3, %ymm0, %ymm0           # * 0.2
    vmovupd %ymm0, (%rdi,%rdx)            # A[i][j..j+3]
    addq    $4, %r9
    cmpq    %rbp, %r9
    jle     .Lvec2
.Lscalar2:
    cmpq    %rcx, %r9
    jg      .Lnextrow2
.Ls2:
    movq    %r9, %rdx
    shlq    $3, %rdx
    vmovsd  (%r11,%rdx), %xmm0      # center
    vaddsd  -8(%r11,%rdx), %xmm0, %xmm0   # + left
    vaddsd  8(%r11,%rdx), %xmm0, %xmm0    # + right
    vaddsd  (%r10,%rdx), %xmm0, %xmm0     # + down
    vaddsd  (%rsi,%rdx), %xmm0, %xmm0     # + up
    vmulsd  %xmm3, %xmm0, %xmm0           # * 0.2
    vmovsd  %xmm0, (%rdi,%rdx)            # A[i][j]
    incq    %r9
    cmpq    %rcx, %r9
    jle     .Ls2
.Lnextrow2:
    incq    %r8
    cmpq    %rcx, %r8
    jle     .Lrow2

.Lstepdone:
    decq    %r12
    jne     .Ltstep

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
