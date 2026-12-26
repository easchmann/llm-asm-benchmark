/* scal: void scal(long n, double a, double *x) */
    .text
    .globl scal
    .type scal, @function

scal:
    /* rdi = n, rsi = x, xmm0 = a */
    /* Broadcast a into all 4 doubles of ymm0 */
    vpermilpd $0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    /* Compute n & ~3 -> rax = number of elements in vector loop */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* Vector loop index */
    xorl    %ecx, %ecx

    /* Check if vector loop should run */
    testq   %rax, %rax
    je      .Lscalar_loop

.Lvector_loop:
    /* Load 4 doubles from x[rcx] */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* Multiply by a (ymm0) */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store back */
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_loop:
    /* rcx already at the vector end */
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop_body:
    /* Load one double, multiply, store */
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop_body

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
