/* jacobi2d: tsteps steps of a 5-point Jacobi stencil.
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * The loop runs 2*tsteps "half-steps"; in each half-step rdx is the
 * source array and rcx the destination; they are swapped afterwards.
 * Per row, r10/rbx/r12 point at source rows i, i-1, i+1 and r11 at
 * destination row i.  ymm15 holds 0.2 in all lanes.
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    addq    %rdi, %rdi                  /* rdi = 2 * tsteps half-steps */
    vbroadcastsd .LC0(%rip), %ymm15    /* 0.2 in all four lanes */

.Lhalfstep:
    /* row pointers for i = 1 */
    movq    %rdx, %rbx                  /* source row i-1 (row 0)       */
    leaq    (%rdx,%rsi,8), %r10         /* source row i   (row 1)       */
    leaq    (%rdx,%rsi,8), %r12
    leaq    (%r12,%rsi,8), %r12         /* source row i+1 (row 2)       */
    leaq    (%rcx,%rsi,8), %r11         /* destination row i (row 1)    */

    movl    $1, %r8d                    /* i = 1 */

.Lrowloop:
    /* rax = end of vector columns: 1 + ((n - 2) & -4) */
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    incq    %rax

    movl    $1, %r9d                    /* j = 1 */
    cmpq    %rax, %r9
    jge     .Lscalar

    /* vector part: 4 columns per iteration */
.Lvecloop:
    vmovupd (%r10,%r9,8), %ymm0         /* centre        A[i][j]   */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0 /* + left        A[i][j-1] */
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0  /* + right       A[i][j+1] */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0   /* + row i+1     A[i+1][j] */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0   /* + row i-1     A[i-1][j] */
    vmulpd  %ymm15, %ymm0, %ymm0         /* * 0.2                   */
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvecloop

.Lscalar:
    leaq    -1(%rsi), %rax              /* scalar and row limit: n - 1 */
    cmpq    %rax, %r9
    jge     .Lrowdone

    /* scalar part: one column per iteration */
.Lscalloop:
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    incq    %r9
    cmpq    %rax, %r9
    jl      .Lscalloop

.Lrowdone:
    /* advance all four row pointers by 8*n bytes (one row) */
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    incq    %r8
    cmpq    %rax, %r8                   /* i < n - 1 ? (rax = n-1) */
    jl      .Lrowloop

    xchgq   %rdx, %rcx                  /* swap source and destination */

    subq    $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
