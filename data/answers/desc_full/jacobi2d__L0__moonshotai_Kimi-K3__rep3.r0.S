/* jacobi2d.S
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step consists of the two half passes
 *     B <- stencil(A)     A <- stencil(B)
 * so we run 2*tsteps identical stencil passes, swapping the src/dst
 * pointers after every pass.  The inner loop over columns uses
 * 4-wide AVX with a short scalar tail.  Only interior cells are
 * written; borders are never touched.  Per-cell arithmetic order
 * matches the C source exactly (center+left+right+south+north)*0.2.
 *
 * Uses only AVX/SSE2 instructions.  No calls.
 */

    .text
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .LC0(%rip), %ymm15    /* ymm15 = 0.2 in all 4 lanes      */

    leaq    (%rdi,%rdi), %rbx          /* rbx = 2*tsteps (pass counter)   */
    movq    %rdx, %r12                 /* r12 = src (initially A)         */
    movq    %rcx, %r13                 /* r13 = dst (initially B)         */
    leaq    (,%rsi,8), %r14            /* r14 = 8*n   (row stride bytes)  */
    leaq    -40(,%rsi,8), %r15         /* r15 = 8*(n-5): last vec offset  */
    leaq    -16(,%rsi,8), %rdi         /* rdi = 8*(n-2): last interior    */

    testq   %rbx, %rbx
    jz      .Lret

.Lpass_loop:
    /* row pointers start at interior row i = 1                          */
    movq    %r12, %r8                  /* r8  = &src[(i-1)*n]  (row 0)    */
    leaq    (%r12,%r14), %r9           /* r9  = &src[i*n]      (row 1)    */
    leaq    (%r9,%r14),  %r10          /* r10 = &src[(i+1)*n]  (row 2)    */
    leaq    (%r13,%r14), %r11          /* r11 = &dst[i*n]      (row 1)    */
    leaq    -2(%rsi), %rdx             /* rdx = n-2 interior rows         */

.Lrow_loop:
    movl    $8, %ecx                   /* rcx = 8*j, j = 1                */
    cmpq    %r15, %rcx
    jg      .Lscalar_entry             /* n < 6: no full vector fits      */

.Lvec_loop:                            /* dst[i][j..j+3] = stencil        */
    vmovupd (%r9,%rcx),   %ymm0        /* center                          */
    vaddpd  -8(%r9,%rcx), %ymm0, %ymm0 /* + left                          */
    vaddpd   8(%r9,%rcx), %ymm0, %ymm0 /* + right                         */
    vaddpd  (%r10,%rcx),  %ymm0, %ymm0 /* + south (row i+1)               */
    vaddpd  (%r8,%rcx),   %ymm0, %ymm0 /* + north (row i-1)               */
    vmulpd  %ymm15, %ymm0, %ymm0       /* * 0.2                           */
    vmovupd %ymm0, (%r11,%rcx)
    addq    $32, %rcx
    cmpq    %r15, %rcx
    jle     .Lvec_loop

.Lscalar_entry:
    cmpq    %rdi, %rcx
    jg      .Lrow_next                 /* no remaining columns            */
.Lscalar_loop:                         /* trailing 1..3 columns (or all   */
    vmovsd  (%r9,%rcx),   %xmm0        /*  columns when n < 6)            */
    vaddsd  -8(%r9,%rcx), %xmm0, %xmm0
    vaddsd   8(%r9,%rcx), %xmm0, %xmm0
    vaddsd  (%r10,%rcx),  %xmm0, %xmm0
    vaddsd  (%r8,%rcx),   %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx)
    addq    $8, %rcx
    cmpq    %rdi, %rcx
    jle     .Lscalar_loop

.Lrow_next:
    addq    %r14, %r8                  /* advance every row by one row    */
    addq    %r14, %r9
    addq    %r14, %r10
    addq    %r14, %r11
    subq    $1, %rdx
    jnz     .Lrow_loop

    movq    %r12, %rax                 /* swap src/dst for the next pass  */
    movq    %r13, %r12
    movq    %rax, %r13

    subq    $1, %rbx
    jnz     .Lpass_loop

.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 0.2
