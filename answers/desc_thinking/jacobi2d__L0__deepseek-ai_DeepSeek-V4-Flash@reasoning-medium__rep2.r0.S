/* x86-64 assembly implementation of jacobi2d */
.section .rodata
.LC2:
    .double 0.2                     /* scalar constant for remainder loops */

.section .text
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

    movq    %rdi, %r12              /* tsteps */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* B */

    /* Load 0.2 into ymm15 for vector ops */
    leaq    .LC2(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    /* early exit if no interior points (n < 3) */
    cmpq    $3, %r13
    jl      .Lend

    /* outer loop over tsteps */
.Louter:
    testq   %r12, %r12
    jle     .Lend

    /* ------------------------------------------------------------
       Phase 1: B(i,j) = 0.2*(A(i,j)+A(i,j-1)+A(i,j+1)+A(i-1,j)+A(i+1,j))
       for 1 <= i,j <= n-2
       ------------------------------------------------------------ */
    movq    $1, %r8                 /* i = 1 */
    movq    %r13, %rax
    subq    $2, %rax                /* r10 = n-2 */
.Lphase1_i:
    cmpq    %rax, %r8
    jg      .Lphase1_done

    /* rcx = i*n */
    movq    %r8, %rcx
    imulq   %r13, %rcx

    movq    %rax, %r11              /* r11 = n-2 (interior columns) */
    movq    $1, %r10                /* j = 1 */

    /* vector loop if possible */
    cmpq    $4, %r11
    jl      .Lphase1_scalar
.Lphase1_vec_loop:
    /* while j <= n-5 (so that j+3 <= n-2) */
    movq    %r11, %rdx
    subq    $3, %rdx
    cmpq    %rdx, %r10
    jg      .Lphase1_scalar

    /* load A row i: rsi = A + i*n*8 */
    leaq    (%r14,%rcx,8), %rsi

    /* center: A[i*n + j] */
    vmovupd (%rsi,%r10,8), %ymm0
    /* left: A[i*n + j-1] */
    vmovupd -8(%rsi,%r10,8), %ymm1
    /* right: A[i*n + j+1] */
    vmovupd 8(%rsi,%r10,8), %ymm2

    /* up: A[(i-1)*n + j] */
    movq    %r13, %rdx
    shlq    $3, %rdx                /* n*8 */
    leaq    (%rsi,%r10,8), %r9
    subq    %rdx, %r9
    vmovupd (%r9), %ymm3

    /* down: A[(i+1)*n + j] */
    addq    %rdx, %r9
    vmovupd (%r9), %ymm4

    /* sum and scale */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    /* store to B[i*n + j] */
    leaq    (%r15,%rcx,8), %rdi
    vmovupd %ymm0, (%rdi,%r10,8)

    addq    $4, %r10
    jmp     .Lphase1_vec_loop

.Lphase1_scalar:
    /* scalar remainder */
.Lphase1_scalar_loop:
    cmpq    %r11, %r10
    jg      .Lphase1_next_row

    leaq    (%r14,%rcx,8), %rsi
    movsd   (%rsi,%r10,8), %xmm0    /* center */
    movsd   -8(%rsi,%r10,8), %xmm1  /* left */
    movsd   8(%rsi,%r10,8), %xmm2   /* right */

    movq    %r13, %rdx
    shlq    $3, %rdx
    leaq    (%rsi,%r10,8), %rdi
    subq    %rdx, %rdi
    movsd   (%rdi), %xmm3           /* up */
    addq    %rdx, %rdi
    movsd   (%rdi), %xmm4           /* down */

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .LC2(%rip), %xmm0

    leaq    (%r15,%rcx,8), %rdi
    movsd   %xmm0, (%rdi,%r10,8)

    incq    %r10
    jmp     .Lphase1_scalar_loop

.Lphase1_next_row:
    incq    %r8
    jmp     .Lphase1_i
.Lphase1_done:

    /* ------------------------------------------------------------
       Phase 2: A(i,j) = 0.2*(B(i,j)+B(i,j-1)+B(i,j+1)+B(i-1,j)+B(i+1,j))
       for 1 <= i,j <= n-2
       ------------------------------------------------------------ */
    movq    $1, %r8                 /* i = 1 */
.Lphase2_i:
    cmpq    %rax, %r8
    jg      .Lphase2_done

    movq    %r8, %rcx
    imulq   %r13, %rcx

    movq    %rax, %r11              /* r11 = n-2 */
    movq    $1, %r10                /* j = 1 */

    cmpq    $4, %r11
    jl      .Lphase2_scalar
.Lphase2_vec_loop:
    movq    %r11, %rdx
    subq    $3, %rdx
    cmpq    %rdx, %r10
    jg      .Lphase2_scalar

    /* load B row i */
    leaq    (%r15,%rcx,8), %rsi
    vmovupd (%rsi,%r10,8), %ymm0
    vmovupd -8(%rsi,%r10,8), %ymm1
    vmovupd 8(%rsi,%r10,8), %ymm2

    movq    %r13, %rdx
    shlq    $3, %rdx
    leaq    (%rsi,%r10,8), %r9
    subq    %rdx, %r9
    vmovupd (%r9), %ymm3
    addq    %rdx, %r9
    vmovupd (%r9), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    /* store to A[i*n + j] */
    leaq    (%r14,%rcx,8), %rdi
    vmovupd %ymm0, (%rdi,%r10,8)

    addq    $4, %r10
    jmp     .Lphase2_vec_loop

.Lphase2_scalar:
.Lphase2_scalar_loop:
    cmpq    %r11, %r10
    jg      .Lphase2_next_row

    leaq    (%r15,%rcx,8), %rsi
    movsd   (%rsi,%r10,8), %xmm0
    movsd   -8(%rsi,%r10,8), %xmm1
    movsd   8(%rsi,%r10,8), %xmm2

    movq    %r13, %rdx
    shlq    $3, %rdx
    leaq    (%rsi,%r10,8), %rdi
    subq    %rdx, %rdi
    movsd   (%rdi), %xmm3
    addq    %rdx, %rdi
    movsd   (%rdi), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .LC2(%rip), %xmm0

    leaq    (%r14,%rcx,8), %rdi
    movsd   %xmm0, (%rdi,%r10,8)

    incq    %r10
    jmp     .Lphase2_scalar_loop

.Lphase2_next_row:
    incq    %r8
    jmp     .Lphase2_i
.Lphase2_done:

    /* end of outer iteration */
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
