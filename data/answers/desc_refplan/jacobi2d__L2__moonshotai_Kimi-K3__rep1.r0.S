/* jacobi2d: tsteps steps of a 5-point Jacobi stencil on the interior
 * (1 <= i,j <= n-2) of two n x n row-major double matrices.
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * One step is two half-steps: B <- f(A) then A <- f(B), where
 *   f(S)ij = 0.2 * (Sij + Si,j-1 + Si,j+1 + Si+1,j + Si-1,j).
 * So we run 2*tsteps half-steps, swapping source/destination after
 * each one; the final values land in A and B exactly as the serial
 * code would leave them.  Border elements are never written.
 *
 * Register use:
 *   rdi   half-steps remaining (2*tsteps)
 *   rsi   n - 1 (loop bound; 8*n byte stride = 8*rsi + 8)
 *   rdx   source array of current half-step
 *   rcx   destination array of current half-step
 *   r10   source row i        rbx   source row i-1
 *   r12   source row i+1      r11   destination row i
 *   r8    row index i         r9    column index j
 *   rax   end of vector part: 1 + ((n-2) & -4)
 *   ymm15 0.2 in all lanes;   ymm0/xmm0 accumulator
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    addq    %rdi, %rdi              /* rdi = 2*tsteps half-steps */
    subq    $1, %rsi                /* rsi = n - 1 */
    movq    %rsi, %rax
    subq    $1, %rax                /* n - 2 */
    andq    $-4, %rax
    addq    $1, %rax                /* rax = 1 + ((n-2) & -4) */
    vbroadcastsd .LC0(%rip), %ymm15 /* 0.2 broadcast */

    .p2align 4
.Lhalfstep:
    /* row pointers for i = 1 (stride between rows is 8*rsi + 8 bytes) */
    leaq    8(%rdx,%rsi,8), %r10    /* source row 1 */
    movq    %rdx, %rbx              /* source row 0 */
    leaq    8(%r10,%rsi,8), %r12    /* source row 2 */
    leaq    8(%rcx,%rsi,8), %r11    /* destination row 1 */
    movq    $1, %r8                 /* i = 1 */

    .p2align 4
.Lrow:
    /* vector part: columns j, j+1, j+2, j+3 at a time */
    movq    $1, %r9
    cmpq    %rax, %r9
    jge     .Lscalar
    .p2align 4
.Lvec:
    vmovupd (%r10,%r9,8), %ymm0             /* centre      */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    /* + left      */
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     /* + right     */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      /* + row i+1   */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      /* + row i-1   */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2       */
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec

    /* scalar remainder, same sum order */
.Lscalar:
    cmpq    %rsi, %r9
    jge     .Lrowdone
    .p2align 4
.Lsc:
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    cmpq    %rsi, %r9
    jl      .Lsc

.Lrowdone:
    leaq    8(%r10,%rsi,8), %r10    /* advance all four rows by 8*n */
    leaq    8(%rbx,%rsi,8), %rbx
    leaq    8(%r12,%rsi,8), %r12
    leaq    8(%r11,%rsi,8), %r11
    addq    $1, %r8
    cmpq    %rsi, %r8               /* i < n-1 ? */
    jl      .Lrow

    xchgq   %rdx, %rcx              /* swap source / destination */
    subq    $1, %rdi
    jne     .Lhalfstep

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
