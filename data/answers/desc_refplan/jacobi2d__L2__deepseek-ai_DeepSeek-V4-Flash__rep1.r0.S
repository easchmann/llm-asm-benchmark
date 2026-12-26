    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   Implementation uses AVX2, no calls.
*/
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    /* r15 = 2*tsteps */
    movq    %rdi, %r15
    addq    %r15, %r15

    /* r13 = n */
    movq    %rsi, %r13

    /* r14 = 8*n */
    leaq    (,%r13,8), %r14

    /* broadcast 0.2 */
    movq    $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm15

    /* rax = vector end: 1 + ((n-2)&-4) */
    leaq    -2(%r13), %rax
    andq    $-4, %rax
    addq    $1, %rax

    /* main half-step loop */
half_step_loop:
    testq   %r15, %r15
    jz      done

    /* setup row pointers for row i=1 */
    leaq    (%rdx,%r14), %r10      /* src row 1 */
    movq    %rdx, %rbx             /* src row 0 */
    leaq    (%rdx,%r14,2), %r12    /* src row 2 */
    leaq    (%rcx,%r14), %r11      /* dst row 1 */

    movq    $1, %r8                /* i = 1 */

row_loop:
    cmpq    $-1, %r13
    leaq    -2(%r13), %r9          /* n-2 for limit check */
    cmpq    %r9, %r8
    jg      row_done

    /* vector part: for j=1 .. rax-1 step 4 */
    movq    $1, %r9                /* j = 1 */
    cmpq    %rax, %r9
    jge     scalar_part

vector_loop:
    /* load centre, left, right, up, down for j */
    vmovupd (%r10,%r9,8), %ymm0    /* A[i][j] */
    vmovupd -8(%r10,%r9,8), %ymm1  /* A[i][j-1] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1   /* A[i][j+1] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1    /* A[i+1][j] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1    /* A[i-1][j] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)    /* store B[i][j] */

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      vector_loop

scalar_part:
    /* scalar for remaining j to n-1 */
    cmpq    $-1, %r13
    leaq    -1(%r13), %rax         /* n-1 (reuse rax) */
scalar_loop:
    cmpq    %rax, %r9
    jge     next_row

    /* scalar load and compute */
    movsd   (%r10,%r9,8), %xmm0
    addsd   -8(%r10,%r9,8), %xmm0
    addsd   8(%r10,%r9,8), %xmm0
    addsd   (%r12,%r9,8), %xmm0
    addsd   (%rbx,%r9,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     scalar_loop

next_row:
    addq    %r14, %r10
    addq    %r14, %rbx
    addq    %r14, %r12
    addq    %r14, %r11
    incq    %r8
    jmp     row_loop

row_done:
    /* swap source and destination */
    xchgq   %rdx, %rcx
    decq    %r15
    jmp     half_step_loop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
