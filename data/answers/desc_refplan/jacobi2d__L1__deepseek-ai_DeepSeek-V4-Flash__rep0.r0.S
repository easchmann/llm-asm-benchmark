/* jacobi2d.S */
    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
void jacobi2d(long tsteps, long n, double *A, double *B)
rdi = tsteps
rsi = n
rdx = A
rcx = B
*/

    .section .rodata
.align 32
.Lc_0_2:
    .double 0.2, 0.2, 0.2, 0.2

    .text
jacobi2d:
    pushq   %rbx
    pushq   %r12
    vzeroupper

    /* Prepare loop count */
    leaq    (%rdi,%rdi), %rdi        /* rdi = 2*tsteps */

    /* Load 0.2 into ymm15 */
    vbroadcastsd .Lc_0_2(%rip), %ymm15

    /* We need n-2 interior cells per row */
    movq    %rsi, %r9
    subq    $2, %r9                     /* r9 = n-2 */

    /* compute vector end: 1 + ((n-2) & ~3) */
    movq    %r9, %rax
    andq    $-4, %rax
    addq    $1, %rax                    /* rax = 1 + ((n-2) & -4) */

.Lhalfstep_loop:
    /* swap source/dest pointers */
    xchgq   %rdx, %rcx

    /* row pointers: 
       source row i = rdx + 8*n
       dest row i = rcx + 8*n
       prev row i-1 = rdx
       next row i+1 = rdx + 16*n
    */
    movq    %rdx, %r10                  /* source row i */
    addq    %rsi, %r10
    shlq    $3, %r10

    movq    %rcx, %r11                  /* dest row i */
    addq    %rsi, %r11
    shlq    $3, %r11

    movq    %rdx, %rbx                  /* prev row i-1 */
    shlq    $3, %rbx

    movq    %rdx, %r12                  /* next row i+1 */
    addq    %rsi, %r12
    addq    %rsi, %r12
    shlq    $3, %r12

    /* row index i = 1 */
    movq    $1, %r8

.Lrow_loop:
    cmp     %rsi, %r8
    jge     .Lrow_done                  /* while i < n-1 */

    /* j vector start */
    movq    $1, %r9

    cmpq    %rax, %r9
    jge     .Lscalar_loop

.Lvector_loop:
    /* stencil: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]) */
    movq    %r9, %rcx
    shlq    $3, %rcx

    /* load center */
    vmovupd (%r10,%rcx), %ymm0
    /* left */
    vmovupd -8(%r10,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* right */
    vmovupd 8(%r10,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* next row */
    vmovupd (%r12,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* prev row */
    vmovupd (%rbx,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_loop:
    cmpq    %rsi, %r9
    jge     .Lscalar_done               /* while j < n-1 */

    movq    %r9, %rcx
    shlq    $3, %rcx

    movsd   (%r10,%rcx), %xmm0          /* center */
    addsd   -8(%r10,%rcx), %xmm0        /* left */
    addsd   8(%r10,%rcx), %xmm0         /* right */
    addsd   (%r12,%rcx), %xmm0          /* next */
    addsd   (%rbx,%rcx), %xmm0          /* prev */
    mulsd   .Lc_0_2(%rip), %xmm0
    movsd   %xmm0, (%r11,%rcx)

    incq    %r9
    jmp     .Lscalar_loop

.Lscalar_done:
    /* advance row pointers by 8*n */
    shlq    $3, %rsi
    addq    %rsi, %r10
    addq    %rsi, %r11
    addq    %rsi, %r12
    addq    %rsi, %rbx
    shrq    $3, %rsi                    /* restore n */

    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    decq    %rdi
    jnz     .Lhalfstep_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
