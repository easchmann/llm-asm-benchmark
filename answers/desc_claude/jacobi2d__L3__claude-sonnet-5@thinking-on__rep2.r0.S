/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Interior elements (1 <= i,j <= n-2) of B are updated from A, then
 * interior elements of A are updated from B, repeated tsteps times.
 */

    .section .rodata
    .align 8
.Lconst_pt2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* SWEEP src, dst
 * Computes, for every interior row i (1..n-2) and column j (1..n-2):
 *   dst[i*n+j] = 0.2 * ( src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                       + src[(i-1)*n+j] + src[(i+1)*n+j] )
 *
 * Uses: rax, rcx, rdx, rsi, rdi, r8, r10, ymm0-ymm4 as scratch.
 * Requires: rbx = n-2 (interior count, used both as row and column bound)
 *           r9  = n*8 (row stride in bytes)
 *           ymm5 = broadcast(0.2)
 */
    .macro SWEEP src, dst
    movq    \src, %rdx          /* rdx = base of src array */
    addq    %r9, %rdx           /* rdx = pointer to start of row i=1 (col 0) */
    movq    \dst, %rsi          /* rsi = base of dst array */
    addq    %r9, %rsi           /* rsi = pointer to start of row i=1 (col 0) */
    movq    %rbx, %rcx          /* rcx = number of rows left = n-2 */
.Lrow\@:
    leaq    8(%rdx), %r8        /* r8 = pc: pointer to column j=1 of this row (src) */
    leaq    8(%rsi), %r10       /* r10 = po: pointer to column j=1 of this row (dst) */
    movq    %rbx, %rdi          /* rdi = columns left = n-2 */
.Lcol\@:
    cmpq    $4, %rdi
    jl      .Lcoltail\@

    vmovupd (%r8), %ymm0         /* center */
    vmovupd -8(%r8), %ymm1       /* left   */
    vmovupd 8(%r8), %ymm2        /* right  */
    movq    %r8, %rax
    subq    %r9, %rax
    vmovupd (%rax), %ymm3        /* up     */
    movq    %r8, %rax
    addq    %r9, %rax
    vmovupd (%rax), %ymm4        /* down   */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r10)

    addq    $32, %r8
    addq    $32, %r10
    subq    $4, %rdi
    jmp     .Lcol\@

.Lcoltail\@:
    testq   %rdi, %rdi
    jz      .Lcoldone\@
.Lcoltailloop\@:
    vmovsd  (%r8), %xmm0
    vmovsd  -8(%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    movq    %r8, %rax
    subq    %r9, %rax
    vmovsd  (%rax), %xmm3
    movq    %r8, %rax
    addq    %r9, %rax
    vmovsd  (%rax), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0

    vmovsd  %xmm0, (%r10)

    addq    $8, %r8
    addq    $8, %r10
    decq    %rdi
    jnz     .Lcoltailloop\@
.Lcoldone\@:
    addq    %r9, %rdx
    addq    %r9, %rsi
    decq    %rcx
    jnz     .Lrow\@
    .endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r13          /* r13 = tsteps */
    movq    %rsi, %r12          /* r12 = n      */
    movq    %rdx, %r14          /* r14 = A      */
    movq    %rcx, %r15          /* r15 = B      */

    leaq    -2(%r12), %rbx      /* rbx = n-2 (interior row/col count) */

    movq    %r12, %r9
    shlq    $3, %r9              /* r9 = n*8 (row stride in bytes) */

    vbroadcastsd .Lconst_pt2(%rip), %ymm5

    testq   %rbx, %rbx
    jle     .Ldone
    testq   %r13, %r13
    jle     .Ldone

.Ltloop:
    SWEEP   %r14, %r15           /* B = f(A) */
    SWEEP   %r15, %r14           /* A = f(B) */
    decq    %r13
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
