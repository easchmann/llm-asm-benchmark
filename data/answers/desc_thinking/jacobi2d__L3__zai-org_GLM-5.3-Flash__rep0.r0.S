/* jacobi2d.s — 5-point Jacobi stencil, AVX (non-VLA) implementation.
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n x n row-major matrices.  For each of tsteps iterations:
 *   interior of B  <- 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   interior of A  <- 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * Border rows/columns are never written (reads of borders are fine, they hold
 * the fixed boundary values).
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    /* Callee-saved registers used: rbx, r12, r13, r14, r15 */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Register map (owned for the whole body):
     *   rdi : tsteps countdown
     *   rsi : n
     *   rdx : A base
     *   rcx : B base
     *   r8  : n*8  (bytes per row)
     *   ymm4/xmm4 : constant 0.2 broadcast
     */
    mov     %rsi, %r8
    shl     $3, %r8                 /* r8 = n*8 */

    vmovapd .Lcst(%rip), %ymm4      /* all lanes = 0.2 */

.Ltstep:
    /* ============================================================
     * Pass 1: compute B interior from A
     * row pointers r10 (A row), r11 (B row) run over rows 1..n-2,
     * i.e. while rowptr < base + (n-1)*n*8.
     * ============================================================ */
    mov     %r8, %r15
    imul    %rsi, %r15              /* n * (n*8) = 8n^2 */
    sub     %r8, %r15               /* (n-1)*n*8 */
    add     %rdx, %r15              /* r15 = A + (n-1) rows = end limit */
    lea     (%rdx,%r8), %r10        /* r10 = A row 1 */
    lea     (%rcx,%r8), %r11        /* r11 = B row 1 */

.LrowB:
    cmp     %r15, %r10
    jae     .LrowBdone

    mov     %r10, %rax
    add     %r8, %rax               /* rax = one past end of this A row */

    mov     %r10, %rbx
    add     $8, %rbx                /* rbx = &Arow[i][1] (current source ptr) */
    mov     %r11, %r12
    add     $8, %r12                /* r12 = &Brow[i][1] (current dest ptr)   */
    mov     %rbx, %r14
    sub     %r8, %r14               /* r14 = rbx - one row (up neighbour)     */

    /* Vector loop: process 4 columns starting at column j where the whole
     * quad j..j+3 is interior: address a must satisfy a <= rowend-40
     * (a+24 <= last interior address rowend-16).
     */
    lea     -40(%rax), %r13
.LvecB:
    cmp     %r13, %rbx
    ja      .LtailB
    vmovupd (%rbx), %ymm0           /* center */
    vaddpd  -8(%rbx), %ymm0, %ymm0  /* + left */
    vaddpd  8(%rbx), %ymm0, %ymm0   /* + right */
    vaddpd  (%r14), %ymm0, %ymm0    /* + up    */
    vaddpd  (%rbx,%r8), %ymm0, %ymm0 /* + down */
    vmulpd  %ymm4, %ymm0, %ymm0     /* * 0.2 */
    vmovupd %ymm0, (%r12)
    add     $32, %rbx
    add     $32, %r12
    add     $32, %r14
    jmp     .LvecB

    /* Scalar tail: remaining interior columns, last one at rowend-16. */
.LtailB:
    lea     -16(%rax), %r13
.LscalB:
    cmp     %r13, %rbx
    ja      .LrowBnext
    movsd   (%rbx), %xmm0
    addsd   -8(%rbx), %xmm0
    addsd   8(%rbx), %xmm0
    addsd   (%r14), %xmm0
    addsd   (%rbx,%r8), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, (%r12)
    add     $8, %rbx
    add     $8, %r12
    add     $8, %r14
    jmp     .LscalB

.LrowBnext:
    add     %r8, %r10
    add     %r8, %r11
    jmp     .LrowB
.LrowBdone:

    /* ============================================================
     * Pass 2: compute A interior from B (mirror image of pass 1)
     * ============================================================ */
    mov     %r8, %r15
    imul    %rsi, %r15
    sub     %r8, %r15
    add     %rcx, %r15              /* r15 = B + (n-1) rows = end limit */
    lea     (%rdx,%r8), %r10        /* r10 = A row 1 (dest)   */
    lea     (%rcx,%r8), %r11        /* r11 = B row 1 (source) */

.LrowA:
    cmp     %r15, %r11
    jae     .LrowAdone

    mov     %r11, %rax
    add     %r8, %rax               /* rax = one past end of this B row */

    mov     %r11, %rbx
    add     $8, %rbx                /* rbx = &Brow[i][1] source */
    mov     %r10, %r12
    add     $8, %r12                /* r12 = &Arow[i][1] dest   */
    mov     %rbx, %r14
    sub     %r8, %r14               /* r14 = up neighbour */

    lea     -40(%rax), %r13
.LvecA:
    cmp     %r13, %rbx
    ja      .LtailA
    vmovupd (%rbx), %ymm0
    vaddpd  -8(%rbx), %ymm0, %ymm0
    vaddpd  8(%rbx), %ymm0, %ymm0
    vaddpd  (%r14), %ymm0, %ymm0
    vaddpd  (%rbx,%r8), %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r12)
    add     $32, %rbx
    add     $32, %r12
    add     $32, %r14
    jmp     .LvecA

.LtailA:
    lea     -16(%rax), %r13
.LscalA:
    cmp     %r13, %rbx
    ja      .LrowAnext
    movsd   (%rbx), %xmm0
    addsd   -8(%rbx), %xmm0
    addsd   8(%rbx), %xmm0
    addsd   (%r14), %xmm0
    addsd   (%rbx,%r8), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, (%r12)
    add     $8, %rbx
    add     $8, %r12
    add     $8, %r14
    jmp     .LscalA

.LrowAnext:
    add     %r8, %r10
    add     %r8, %r11
    jmp     .LrowA
.LrowAdone:

    /* next timestep */
    dec     %rdi
    jnz     .Ltstep

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  32
.Lcst:
    .double 0.2, 0.2, 0.2, 0.2
