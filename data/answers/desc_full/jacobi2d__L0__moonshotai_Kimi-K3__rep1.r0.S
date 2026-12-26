/* jacobi2d.S
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Row-major n x n double matrices.  Each time step:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i, j <= n-2.
 *
 * The loop over time steps is folded into 2*tsteps identical "half steps"
 * that alternate src/dst between A and B.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdx, %r10              /* r10 = src (starts as A) */
        movq    %rcx, %r11              /* r11 = dst (starts as B) */

        leaq    (%rdi,%rdi), %rdi       /* rdi = 2*tsteps half-step counter */
        movq    %rsi, %rdx
        shlq    $3, %rdx                /* rdx = row stride in bytes = 8*n   */
        subq    $2, %rsi                /* rsi = m = n-2 (interior extent)   */
        movq    %rsi, %rcx
        shlq    $3, %rcx                /* rcx = 8*m = byte offset of last
                                           interior column (j = m)          */
        movq    %rsi, %r8
        shrq    $2, %r8                 /* r8 = m/4 vector blocks per row    */
        shlq    $5, %r8
        addq    $8, %r8                 /* r8 = 8 + 32*(m/4): end offset of
                                           the vectorized part of a row     */

        vbroadcastsd .LC0(%rip), %ymm5  /* ymm5 = {0.2, 0.2, 0.2, 0.2}     */

/* ------------------------------------------------------------------ */
/* One half step: dst[i][j] = 0.2 * (5-point stencil of src)          */
/* ------------------------------------------------------------------ */
.half_step:
        leaq    (%r10,%rdx), %r9        /* r9  = &src[1][.:]  (center, i=1) */
        leaq    (%r11,%rdx), %rbx       /* rbx = &dst[1][.:]                */
        movq    %r10, %r12              /* r12 = &src[0][.:]  (up)          */
        leaq    (%r10,%rdx,2), %r13     /* r13 = &src[2][.:]  (down)        */
        movq    %rsi, %r14              /* r14 = row counter = m            */

.row_loop:
        movq    $8, %rax                /* rax = byte offset of column j=1  */

        /* ---- vector part: 4 columns per iteration ---- */
.vec_loop:
        cmpq    %r8, %rax
        jae     .vec_done
        vmovupd (%r9,%rax),   %ymm0     /* center[j..j+3]  */
        vmovupd -8(%r9,%rax), %ymm1     /* left  [j-1..]   */
        vmovupd 8(%r9,%rax),  %ymm2     /* right [j+1..]   */
        vmovupd (%r13,%rax),  %ymm3     /* down  [i+1]     */
        vmovupd (%r12,%rax),  %ymm4     /* up    [i-1]     */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%rax)
        addq    $32, %rax
        jmp     .vec_loop
.vec_done:

        /* ---- scalar part: remaining 0..3 columns ---- */
.scalar_loop:
        cmpq    %rcx, %rax              /* while (rax <= 8*m) */
        ja      .row_done
        vmovsd  (%r9,%rax),   %xmm0
        vmovsd  -8(%r9,%rax), %xmm1
        vmovsd  8(%r9,%rax),  %xmm2
        vmovsd  (%r13,%rax),  %xmm3
        vmovsd  (%r12,%rax),  %xmm4
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%rax)
        addq    $8, %rax
        jmp     .scalar_loop
.row_done:

        addq    %rdx, %r9               /* advance all four row pointers */
        addq    %rdx, %rbx
        addq    %rdx, %r12
        addq    %rdx, %r13
        decq    %r14
        jnz     .row_loop

        /* swap src and dst for the next half step */
        movq    %r10, %rax
        movq    %r11, %r10
        movq    %rax, %r11

        decq    %rdi
        jnz     .half_step

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
