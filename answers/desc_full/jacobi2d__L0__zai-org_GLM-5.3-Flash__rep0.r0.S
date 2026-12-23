# ---------------------------------------------------------------------------
# jacobi2d(long tsteps, long n, double *A, double *B)
#
# 5-point Jacobi stencil over an n x n row-major grid, run for tsteps
# time steps.  Each time step sweeps A -> B and then B -> A using the
# stencil  0.2 * (c + w + e + s + n).  Only interior elements
# (1 <= i,j <= n-2) of both arrays are written; boundaries are fixed.
# ---------------------------------------------------------------------------

    .text

# ---------------------------------------------------------------------------
# Macro: one full sweep (one of the two nested i/j loops) of the stencil.
#   \src = register holding source matrix base pointer (%r13 = A, %r14 = B)
#   \dst = register holding destination matrix base pointer
#
# Register usage inside the macro:
#   %r8  = &src[(i-1)*n + j]   (up)
#   %r9  = &src[(i+1)*n + j]   (down)
#   %r10 = &src[i*n + j]       (center row)
#   %rsi = &dst[i*n + j]       (destination row)
#   %rdi = remaining row count (n-2)
#   %rcx = remaining column elements (vector chunks / scalar tail)
#   %r12 = n
#   %r15 = number of 4-element AVX2 chunks per row = (n-2)/4
#   %rbp = scalar tail elements per row = (n-2) % 4
#   %ymm5 = broadcast constant 0.2 (its low lane doubles as xmm 0.2)
# ---------------------------------------------------------------------------
.macro STENCIL src, dst
    /* r10 = &src[1*n + 1]      : first interior element of row 1      */
    lea  8(\src, %r12, 8), %r10
    /* r8  = &src[0*n + 1]      : "up" row pointer                     */
    lea  8(\src), %r8
    /* r9  = &src[2*n + 1]      : "down" row pointer                   */
    lea  (%r10, %r12, 8), %r9
    /* rsi = &dst[1*n + 1]      : destination of row 1                 */
    lea  8(\dst, %r12, 8), %rsi

    mov  %r12, %rdi
    sub  $2, %rdi                 /* number of interior rows = n - 2       */

.Lrow\@:
    /* ---------------- vector part: 4 columns per iteration -------------- */
    mov  %r15, %rcx
    test %rcx, %rcx
    jz   .Ltail\@
.Lvec\@:
    vmovupd -8(%r10), %ymm1       /* A[i][j-1 .. j+2]   (left neighbours) */
    vmovupd  (%r10), %ymm2        /* A[i][j   .. j+3]   (center)          */
    vmovupd  8(%r10), %ymm3       /* A[i][j+1 .. j+4]   (right neighbours)*/
    vaddpd   %ymm2, %ymm1, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0
    vmovupd  (%r8),  %ymm1        /* A[i-1][j .. j+3]   (north)           */
    vmovupd  (%r9),  %ymm2        /* A[i+1][j .. j+3]   (south)           */
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm5, %ymm0, %ymm0  /* multiply by 0.2                      */
    vmovupd  %ymm0, (%rsi)
    add      $32, %r10
    add      $32, %r8
    add      $32, %r9
    add      $32, %rsi
    dec      %rcx
    jnz      .Lvec\@

.Ltail\@:
    /* ---------------- scalar part: remaining (n-2) & 3 elements --------- */
    mov  %rbp, %rcx
    test %rcx, %rcx
    jz   .Lnrow\@
.Lsca\@:
    vmovsd -8(%r10), %xmm1
    vmovsd  (%r10),  %xmm2
    vmovsd  8(%r10), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%r8),  %xmm0, %xmm0
    vaddsd  (%r9),  %xmm0, %xmm0
    vmulsd  %xmm5,  %xmm0, %xmm0
    vmovsd  %xmm0,  (%rsi)
    add     $8, %r10
    add     $8, %r8
    add     $8, %r9
    add     $8, %rsi
    dec     %rcx
    jnz     .Lsca\@

.Lnrow\@:
    /* advance all four row pointers by one row (n * 8 bytes) */
    lea  (%r10, %r12, 8), %r10
    lea  (%r8,  %r12, 8), %r8
    lea  (%r9,  %r12, 8), %r9
    lea  (%rsi, %r12, 8), %rsi
    dec  %rdi
    jnz  .Lrow\@
.endm

    .section .rodata
    .align 8
.Lc02:
    .double 0.2, 0.2

    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    /* rsp % 16 == 8 on entry */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                 /* realign stack to 16 bytes */

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B  (System V) */
    mov  %rdi, %rbx               /* rbx = tsteps counter                 */
    mov  %rsi, %r12               /* r12 = n                              */
    mov  %rdx, %r13               /* r13 = A                              */
    mov  %rcx, %r14               /* r14 = B                              */

    /* interior width per row  m = n - 2 */
    mov  %r12, %rax
    sub  $2, %rax
    mov  %rax, %r15               /* r15 = m / 4  : AVX2 chunks per row   */
    shr  $2, %r15
    mov  %rax, %rbp               /* rbp = m % 4  : scalar tail elements  */
    and  $3, %rbp

    vbroadcastsd .Lc02(%rip), %ymm5   /* ymm5 = {0.2, 0.2, 0.2, 0.2}      */

.Ltstep:
    /* ---- phase 1: B = stencil(A) ---- */
    STENCIL %r13, %r14

    /* ---- phase 2: A = stencil(B) ---- */
    STENCIL %r14, %r13

    dec  %rbx
    jnz  .Ltstep

    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
