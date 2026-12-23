/* x86-64 AT&T syntax, SysV ABI
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B are n x n x n arrays, index (i,j,k) -> (i*n+j)*n+k, element = 8 bytes.
 * Boundary elements (i,j,k in {0, n-1}) are never touched.
 *
 * Register plan (constants, kept for the whole function):
 *   r12 = A
 *   r13 = B
 *   r14 = tsteps (decremented)
 *   r15 = strideI  = n*n*8   (byte step for i)
 *   rbp = strideJ  = n*8     (byte step for j)
 *   rbx = boundI   = (n-2)*strideI
 *   r11 = boundJrel= (n-2)*strideJ
 *   r10 = boundKrel= (n-2)*8
 *   xmm14 = 6.0
 *   xmm15 = 0.125
 *
 * Working registers inside PASS (per i,j,k loop nest):
 *   rsi = offset_i   (byte offset of A[i][0][0] from base)
 *   rdi = offset_ij  (byte offset of A[i][j][0] from base)
 *   rcx = offset     (byte offset of A[i][j][k] from base)
 *   rdx = boundJ_actual (per-i bound for offset_ij)
 *   r8  = boundK_actual (per-j bound for offset)
 *   rax = scratch address temp
 */

    .section .rodata
    .align 8
.Lconst6:
    .double 6.0
.Lconst0125:
    .double 0.125

    .text

    .macro PASS src, dst
    movq    %r15, %rsi          /* offset_i = strideI  (i = 1) */
1:
    cmpq    %rbx, %rsi
    jg      8f

    leaq    (%rsi,%r11,1), %rdx /* boundJ_actual = offset_i + boundJrel */
    leaq    (%rsi,%rbp,1), %rdi /* offset_ij = offset_i + strideJ (j = 1) */
2:
    cmpq    %rdx, %rdi
    jg      7f

    leaq    (%rdi,%r10,1), %r8  /* boundK_actual = offset_ij + boundKrel */
    leaq    8(%rdi), %rcx        /* offset = offset_ij + 8 (k = 1) */
3:
    cmpq    %r8, %rcx
    jg      6f

    movsd   (\src,%rcx,1), %xmm0     /* center */

    leaq    (%rcx,%r15,1), %rax
    movsd   (\src,%rax,1), %xmm1     /* i+1 */
    movq    %rcx, %rax
    subq    %r15, %rax
    movsd   (\src,%rax,1), %xmm2     /* i-1 */

    leaq    (%rcx,%rbp,1), %rax
    movsd   (\src,%rax,1), %xmm3     /* j+1 */
    movq    %rcx, %rax
    subq    %rbp, %rax
    movsd   (\src,%rax,1), %xmm4     /* j-1 */

    leaq    8(%rcx), %rax
    movsd   (\src,%rax,1), %xmm5     /* k+1 */
    leaq    -8(%rcx), %rax
    movsd   (\src,%rax,1), %xmm6     /* k-1 */

    addsd   %xmm2, %xmm1             /* xmm1 = (i+1)+(i-1) */
    addsd   %xmm4, %xmm3             /* xmm3 = (j+1)+(j-1) */
    addsd   %xmm6, %xmm5             /* xmm5 = (k+1)+(k-1) */
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1             /* xmm1 = sum of six neighbors */

    movsd   %xmm0, %xmm7
    mulsd   %xmm14, %xmm7            /* xmm7 = 6*center */
    subsd   %xmm7, %xmm1             /* xmm1 = sum6 - 6*center */
    mulsd   %xmm15, %xmm1            /* xmm1 = 0.125*(sum6 - 6*center) */
    addsd   %xmm0, %xmm1             /* xmm1 = center + 0.125*(...) */

    movsd   %xmm1, (\dst,%rcx,1)

    addq    $8, %rcx
    jmp     3b
6:
    addq    %rbp, %rdi
    jmp     2b
7:
    addq    %r15, %rsi
    jmp     1b
8:
    .endm

    .globl heat3d
    .type heat3d,@function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %r14           /* tsteps */
    movq    %rdx, %r12           /* A */
    movq    %rcx, %r13           /* B */
    movq    %rsi, %rax           /* n */

    movq    %rax, %rdx
    imulq   %rax, %rdx           /* rdx = n*n */
    leaq    0(,%rdx,8), %r15     /* strideI = n*n*8 */
    leaq    0(,%rax,8), %rbp     /* strideJ = n*8 */
    leaq    -2(%rax), %rcx       /* cnt = n-2 */

    movq    %r15, %rbx
    imulq   %rcx, %rbx           /* boundI = strideI*cnt */

    movq    %rbp, %r11
    imulq   %rcx, %r11           /* boundJrel = strideJ*cnt */

    leaq    0(,%rcx,8), %r10     /* boundKrel = cnt*8 */

    movsd   .Lconst6(%rip), %xmm14
    movsd   .Lconst0125(%rip), %xmm15

    testq   %r14, %r14
    jle     .Lend_outer

.Louter:
    PASS %r12, %r13               /* B <- f(A) */
    PASS %r13, %r12               /* A <- f(B) */
    decq    %r14
    jnz     .Louter

.Lend_outer:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size heat3d, .-heat3d
