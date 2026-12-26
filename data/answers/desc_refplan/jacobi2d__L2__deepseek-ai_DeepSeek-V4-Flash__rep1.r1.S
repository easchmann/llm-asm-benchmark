    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*  void jacobi2d(long tsteps, long n, double *A, double *B)  */
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    /* r15 = 2*tsteps (half steps) */
    movq    %rdi, %r15
    addq    %r15, %r15

    /* r13 = n */
    movq    %rsi, %r13

    /* r14 = 8*n */
    leaq    (,%r13,8), %r14

    /* Broadcast 0.2 into ymm15 */
    movq    $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm15

half_step_loop:
    testq   %r15, %r15
    jz      done

    /* Row pointers for row i=1:
       source = rdx, destination = rcx */
    leaq    (%rdx,%r14), %r10      /* source row 1 */
    movq    %rdx, %rbx             /* source row 0 */
    leaq    (%rdx,%r14,2), %r12    /* source row 2 */
    leaq    (%rcx,%r14), %r11      /* dest   row 1 */

    movq    $1, %r8                /* i = 1 */
    leaq    -2(%r13), %r9          /* n-2 (limit for interior rows) */

row_loop:
    cmpq    %r9, %r8
    jg      row_done               /* if i > n-2, done with rows */

    /* Vector part: j from 1 to vec_end-1, where vec_end = 1+((n-2)&-4) */
    movq    $1, %rax               /* vector end */
    movq    %r13, %rcx
    subq    $2, %rcx               /* n-2 */
    andq    $-4, %rcx
    addq    $1, %rcx               /* vec_end */
    movq    $1, %rsi               /* j = 1 */

    cmpq    %rcx, %rsi
    jge     scalar_part_start

vector_loop:
    vmovupd (%r10,%rsi,8), %ymm0   /* A[i][j] */
    vmovupd -8(%r10,%rsi,8), %ymm1 /* A[i][j-1] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%rsi,8), %ymm1  /* A[i][j+1] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%rsi,8), %ymm1   /* A[i+1][j] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%rsi,8), %ymm1   /* A[i-1][j] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)

    addq    $4, %rsi
    cmpq    %rcx, %rsi
    jl      vector_loop

scalar_part_start:
    /* j goes from rsi (current j) to n-2 */
    leaq    -1(%r13), %rdi         /* n-1 (index of last interior column) */
scalar_loop:
    cmpq    %rdi, %rsi
    jge     next_row

    movsd   (%r10,%rsi,8), %xmm0
    addsd   -8(%r10,%rsi,8), %xmm0
    addsd   8(%r10,%rsi,8), %xmm0
    addsd   (%r12,%rsi,8), %xmm0
    addsd   (%rbx,%rsi,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%rsi,8)

    incq    %rsi
    jmp     scalar_loop

next_row:
    addq    %r14, %r10
    addq    %r14, %rbx
    addq    %r14, %r12
    addq    %r14, %r11
    incq    %r8
    jmp     row_loop

row_done:
    xchgq   %rdx, %rcx             /* swap source/dest */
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
