/* jacobi2d: 5-point Jacobi stencil on an n x n grid, tsteps iterations.
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * The two interior updates per iteration are handled as 2*tsteps
 * half-steps; source and destination are swapped after each one.
 * Only interior elements (1 <= i,j <= n-2) are written.
 */
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    addq    %rdi, %rdi              /* rdi = 2*tsteps half-steps remaining */

    /* rax = 1 + ((n - 2) & -4): end column of the vector part */
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax

    leaq    -1(%rsi), %r8           /* r8 = n - 1 (row and scalar-column bound) */

    vbroadcastsd .LC2(%rip), %ymm15 /* ymm15 = 0.2 in all lanes */

.Lhalfstep:
    /* Row pointers for i = 1 (addresses use scale-8 lea: 8*n bytes per row) */
    movq    %rdx, %rbx              /* rbx = source row i-1 (row 0) */
    leaq    (%rdx,%rsi,8), %r10     /* r10 = source row i   (row 1) */
    leaq    (%r10,%rsi,8), %r12     /* r12 = source row i+1 (row 2) */
    leaq    (%rcx,%rsi,8), %r11     /* r11 = dest   row i   (row 1) */
    movl    $1, %r13d               /* i = 1 */

.Lrow:
    movl    $1, %r9d                /* j = 1 */
    jmp     .Lvectest

    /* Vector part: 4 columns per iteration, while j < rax */
.Lvecloop:
    vmovupd (%r10,%r9,8), %ymm0             /* A[i][j]   */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    /* A[i][j-1] */
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0    /* A[i][j+1] */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      /* A[i+1][j] */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      /* A[i-1][j] */
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
.Lvectest:
    cmpq    %rax, %r9
    jl      .Lvecloop

    /* Scalar part: one column per iteration, while j < n-1 */
.Lscaltest:
    cmpq    %r8, %r9
    jge     .Lrowdone
    vmovsd  (%r10,%r9,8), %xmm0             /* A[i][j]   */
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0    /* A[i][j-1] */
    vaddsd   8(%r10,%r9,8), %xmm0, %xmm0    /* A[i][j+1] */
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0      /* A[i+1][j] */
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0      /* A[i-1][j] */
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    jmp     .Lscaltest
.Lrowdone:

    /* Advance all four row pointers by one row (8*n bytes) */
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    addq    $1, %r13                /* i++ */
    cmpq    %r8, %r13               /* while i < n-1 */
    jl      .Lrow

    xchgq   %rdx, %rcx              /* swap source and destination */
    subq    $1, %rdi
    jnz     .Lhalfstep

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC2:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
