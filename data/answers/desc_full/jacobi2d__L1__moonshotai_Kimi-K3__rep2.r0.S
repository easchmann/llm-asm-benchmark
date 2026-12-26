# jacobi2d.S
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Iterates tsteps times:
#   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
#   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
# for 1 <= i,j <= n-2.  Border elements are never written.
#
# System V AMD64, GNU as, AT&T syntax.  Uses AVX (4 doubles per vector).

    .section .rodata
    .align 8
.Lc0p2:
    .double 0.2

    .text

# ---------------------------------------------------------------------------
# One Jacobi pass:  dst <- 0.2 * 5-point stencil of src, interior only.
#
# Register use inside the macro:
#   \src, \dst : matrix base pointers (register arguments)
#   rsi        : n
#   r11        : row stride in bytes (8*n)
#   rax        : &src[i][j]      (center)
#   rbx        : &src[i+1][j]    (south)
#   r13        : &src[i-1][j]    (north)
#   r14        : &dst[i][j]
#   r12        : interior rows remaining
#   r15        : interior columns remaining in current row
#   ymm15      : broadcast 0.2
# ---------------------------------------------------------------------------
.macro PASS src, dst
    leaq    (\src,%r11), %rax
    addq    $8, %rax                # rax = &src[1][1]
    leaq    (%rax,%r11), %rbx       # rbx = &src[2][1]
    movq    %rax, %r13
    subq    %r11, %r13              # r13 = &src[0][1]
    leaq    (\dst,%r11), %r14
    addq    $8, %r14                # r14 = &dst[1][1]

    movq    %rsi, %r12
    subq    $2, %r12                # n-2 interior rows

.Lrow\@:
    movq    %rsi, %r15
    subq    $2, %r15                # n-2 interior columns

    cmpq    $4, %r15
    jb      .Ltail\@

# --- vector loop: 4 columns per iteration ---
.Lvec\@:
    vmovupd (%rax), %ymm0           # src[i][j]
    vaddpd  -8(%rax), %ymm0, %ymm0  # + src[i][j-1]
    vaddpd  8(%rax), %ymm0, %ymm0   # + src[i][j+1]
    vaddpd  (%rbx), %ymm0, %ymm0    # + src[i+1][j]
    vaddpd  (%r13), %ymm0, %ymm0    # + src[i-1][j]
    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovupd %ymm0, (%r14)           # dst[i][j]

    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r15
    cmpq    $4, %r15
    jae     .Lvec\@

.Ltail\@:
    testq   %r15, %r15
    jz      .Lnextrow\@

# --- scalar remainder: up to 3 columns ---
.Lscal\@:
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vaddsd  (%rbx), %xmm0, %xmm0
    vaddsd  (%r13), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)

    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jnz     .Lscal\@

.Lnextrow\@:
    # pointers sit at column n-1 of the current row; advance to
    # column 1 of the next row (+2 doubles = +16 bytes)
    addq    $16, %rax
    addq    $16, %rbx
    addq    $16, %r13
    addq    $16, %r14
    decq    %r12
    jnz     .Lrow\@
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r11
    shlq    $3, %r11                # r11 = 8*n = row stride in bytes

    vbroadcastsd .Lc0p2(%rip), %ymm15

    movq    %rdx, %r8               # r8 = A
    movq    %rcx, %r9               # r9 = B

.Ltstep:
    PASS    %r8, %r9                # B <- 0.2 * stencil(A)
    PASS    %r9, %r8                # A <- 0.2 * stencil(B)

    decq    %rdi
    jnz     .Ltstep

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
