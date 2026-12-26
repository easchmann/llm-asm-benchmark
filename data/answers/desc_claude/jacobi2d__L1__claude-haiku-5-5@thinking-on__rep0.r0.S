/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 * Uses SSE2 packed doubles (two interior points per iteration) with a
 * scalar tail. Addition order matches the reference expression
 * 0.2 * (c + left + right + down + up), so results are bit-identical
 * to a straightforward scalar implementation.
 */

    .section .rodata
    .align 8
.LC_point2:
    .double 0.2

    .text

/* One Jacobi sweep: dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                                      + src[i+1][j] + src[i-1][j])
 * for 1 <= i <= n-2, 1 <= j <= n-2.
 *
 * Register contract (set up in the prologue):
 *   r8  = row stride in bytes (n*8)
 *   r10 = n-1 (exclusive i bound)
 *   r12 = n-1 (exclusive j bound)
 *   xmm15 = {0.2, 0.2}
 * Scratch: rax (src row i), rbx (dst row i), r9 (i), r11 (j),
 *          r14 (src row i+1), r15 (src row i-1), rsi (temp)
 */
    .macro SWEEP SRC, DST
    lea     (%\SRC,%r8), %rax          /* src row 1 */
    lea     (%\DST,%r8), %rbx          /* dst row 1 */
    mov     $1, %r9                    /* i = 1 */
.Li_\@:
    cmp     %r10, %r9
    jge     .Li_end_\@
    lea     (%rax,%r8), %r14           /* src row i+1 */
    mov     %rax, %r15
    sub     %r8, %r15                  /* src row i-1 */
    mov     $1, %r11                   /* j = 1 */

    /* Packed loop: two points (j, j+1) per iteration */
.Lj2_\@:
    lea     2(%r11), %rsi
    cmp     %r12, %rsi
    jg      .Lj1_\@                    /* fewer than 2 points remain */
    movupd  (%rax,%r11,8), %xmm0       /* [A[i][j],   A[i][j+1]]   */
    movupd  -8(%rax,%r11,8), %xmm1     /* [A[i][j-1], A[i][j]]     */
    movupd  8(%rax,%r11,8), %xmm2      /* [A[i][j+1], A[i][j+2]]   */
    movupd  (%r14,%r11,8), %xmm3       /* [A[i+1][j], A[i+1][j+1]] */
    movupd  (%r15,%r11,8), %xmm4       /* [A[i-1][j], A[i-1][j+1]] */
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    mulpd   %xmm15, %xmm0
    movupd  %xmm0, (%rbx,%r11,8)
    add     $2, %r11
    jmp     .Lj2_\@

    /* Scalar tail: at most one point remains */
.Lj1_\@:
    cmp     %r12, %r11
    jge     .Lj_end_\@
    movsd   (%rax,%r11,8), %xmm0
    addsd   -8(%rax,%r11,8), %xmm0
    addsd   8(%rax,%r11,8), %xmm0
    addsd   (%r14,%r11,8), %xmm0
    addsd   (%r15,%r11,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rbx,%r11,8)

.Lj_end_\@:
    add     %r8, %rax
    add     %r8, %rbx
    inc     %r9
    jmp     .Li_\@
.Li_end_\@:
    .endm

    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lret

    movsd   .LC_point2(%rip), %xmm15
    unpcklpd %xmm15, %xmm15            /* broadcast 0.2 to both lanes */

    mov     %rsi, %r8
    shl     $3, %r8                    /* r8 = n*8 (row stride in bytes) */
    lea     -1(%rsi), %r10             /* i bound: n-1 (exclusive) */
    mov     %r10, %r12                 /* j bound: n-1 (exclusive) */

.Ltime:
    SWEEP   rdx, rcx                   /* A -> B */
    SWEEP   rcx, rdx                   /* B -> A */
    dec     %rdi
    jnz     .Ltime

.Lret:
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
