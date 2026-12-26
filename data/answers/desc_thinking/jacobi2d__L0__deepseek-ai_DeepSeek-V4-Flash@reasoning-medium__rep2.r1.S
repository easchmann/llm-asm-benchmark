/* x86-64 assembly implementation of jacobi2d */
    .section .rodata
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* void jacobi2d(long tsteps, long n, double *A, double *B) */
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* broadcast 0.2 to ymm15 for vector operations */
    leaq    .LC0(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    /* if n < 3 there is no interior, exit */
    cmpq    $3, %r13
    jl      .Lend

    /* outer time-step loop */
.Louter:
    testq   %r12, %r12
    jle     .Lend

    /* ------------------------------------------------------------
       Phase 1: B(i,j) = 0.2*(A(i,j)+A(i,j-1)+A(i,j+1)+
                               A(i-1,j)+A(i+1,j))
       for 1 <= i,j <= n-2
       ------------------------------------------------------------ */
    movq    $1, %r8             /* i = 1 */
    movq    %r13, %rax
    subq    $2, %rax            /* rax = n-2 */

.Lph1_i:
    cmpq    %rax, %r8
    jg      .Lph1_done

    movq    %r8, %rcx
    imulq   %r13, %rcx          /* rcx = i*n */
    leaq    (%r14,%rcx,8), %rsi /* rsi = A + i*n*8 */
    leaq    (%r15,%rcx,8), %rdi /* rdi = B + i*n*8 */

    movq    $1, %r10            /* j = 1 */

    /* use vector loop if there are at least 4 interior columns */
    cmpq    $4, %rax
    jl      .Lph1_scalar

.Lph1_vec_loop:
    /* while j <= n-5 (so j+3 <= n-2) */
    movq    %rax, %rdx
    subq    $3, %rdx
    cmpq    %rdx, %r10
    jg      .Lph1_scalar

    /* load current row block: A[i][j..j+3] */
    leaq    (%rsi,%r10,8), %r9  /* r9 = &A[i][j] */
    vmovupd (%r9), %ymm0        /* center */
    vmovupd -8(%r9), %ymm1      /* left   */
    vmovupd 8(%r9), %ymm2       /* right  */

    /* compute A[i-1][j..j+3] and A[i+1][j..j+3] */
    movq    %r13, %rdx
    shlq    $3, %rdx            /* rdx = n*8 */
    subq    %rdx, %r9           /* r9 = &A[i-1][j] */
    vmovupd (%r9), %ymm3        /* up      */
    addq    %rdx, %r9
    addq    %rdx, %r9           /* r9 = &A[i+1][j] */
    vmovupd (%r9), %ymm4        /* down    */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%r10,8)    /* B[i][j..j+3] */

    addq    $4, %r10
    jmp     .Lph1_vec_loop

.Lph1_scalar:
.Lph1_scalar_loop:
    cmpq    %rax, %r10
    jg      .Lph1_next_row

    leaq    (%rsi,%r10,8), %r9  /* r9 = &A[i][j] */
    movsd   (%r9), %xmm0        /* center */
    movsd   -8(%r9), %xmm1      /* left   */
    movsd   8(%r9), %xmm2       /* right  */

    movq    %r13, %rdx
    shlq    $3, %rdx            /* rdx = n*8 */
    subq    %rdx, %r9           /* r9 = &A[i-1][j] */
    movsd   (%r9), %xmm3        /* up      */
    addq    %rdx, %r9
    addq    %rdx, %r9           /* r9 = &A[i+1][j] */
    movsd   (%r9), %xmm4        /* down    */

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .LC0(%rip), %xmm0

    movsd   %xmm0, (%rdi,%r10,8)    /* B[i][j] */

    incq    %r10
    jmp     .Lph1_scalar_loop

.Lph1_next_row:
    incq    %r8
    jmp     .Lph1_i

.Lph1_done:

    /* ------------------------------------------------------------
       Phase 2: A(i,j) = 0.2*(B(i,j)+B(i,j-1)+B(i,j+1)+
                               B(i-1,j)+B(i+1,j))
       ------------------------------------------------------------ */
    movq    $1, %r8             /* i = 1 */

.Lph2_i:
    cmpq    %rax, %r8
    jg      .Lph2_done

    movq    %r8, %rcx
    imulq   %r13, %rcx          /* rcx = i*n */
    leaq    (%r15,%rcx,8), %rsi /* rsi = B + i*n*8 */
    leaq    (%r14,%rcx,8), %rdi /* rdi = A + i*n*8 */

    movq    $1, %r10            /* j = 1 */

    cmpq    $4, %rax
    jl      .Lph2_scalar

.Lph2_vec_loop:
    movq    %rax, %rdx
    subq    $3, %rdx
    cmpq    %rdx, %r10
    jg      .Lph2_scalar

    leaq    (%rsi,%r10,8), %r9  /* r9 = &B[i][j] */
    vmovupd (%r9), %ymm0
    vmovupd -8(%r9), %ymm1
    vmovupd 8(%r9), %ymm2

    movq    %r13, %rdx
    shlq    $3, %rdx
    subq    %rdx, %r9           /* &B[i-1][j] */
    vmovupd (%r9), %ymm3
    addq    %rdx, %r9
    addq    %rdx, %r9           /* &B[i+1][j] */
    vmovupd (%r9), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%r10,8)    /* A[i][j..j+3] */

    addq    $4, %r10
    jmp     .Lph2_vec_loop

.Lph2_scalar:
.Lph2_scalar_loop:
    cmpq    %rax, %r10
    jg      .Lph2_next_row

    leaq    (%rsi,%r10,8), %r9  /* &B[i][j] */
    movsd   (%r9), %xmm0
    movsd   -8(%r9), %xmm1
    movsd   8(%r9), %xmm2

    movq    %r13, %rdx
    shlq    $3, %rdx
    subq    %rdx, %r9           /* &B[i-1][j] */
    movsd   (%r9), %xmm3
    addq    %rdx, %r9
    addq    %rdx, %r9           /* &B[i+1][j] */
    movsd   (%r9), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .LC0(%rip), %xmm0

    movsd   %xmm0, (%rdi,%r10,8)    /* A[i][j] */

    incq    %r10
    jmp     .Lph2_scalar_loop

.Lph2_next_row:
    incq    %r8
    jmp     .Lph2_i

.Lph2_done:

    decq    %r12
    jmp     .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size jacobi2d, .-jacobi2d
