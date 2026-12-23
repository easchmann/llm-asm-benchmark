.section .rodata
.align 32
one_third:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */
    movq    %rdi, %rbx          /* tsteps counter */
    movq    %rsi, %r12          /* n */
    movq    %rdx, %r13          /* A base pointer */
    movq    %rcx, %r14          /* B base pointer */

    /* Precompute loop bounds */
    movq    %r12, %r10
    subq    $5, %r10            /* n-5 (last vectorized start index) */
    movq    %r12, %r11
    subq    $2, %r11            /* n-2 (last interior index) */

    /* Load constant 1/3 into ymm15 (broadcast to all 4 lanes) */
    vbroadcastsd one_third(%rip), %ymm15

.Louter:
    /* ------------------- First stencil: B from A ------------------- */
    /* Vectorized loop for i = 1 .. n-5 step 4 */
    movq    $1, %r15            /* i = 1 */
    cmpq    %r15, %r10
    jl      .Lvec_done_AB       /* if 1 > n-5, skip vectorized loop */

.Lvec_loop_AB:
    /* Load A[i-1 .. i+2], A[i .. i+3], A[i+1 .. i+4] */
    vmovupd (%r13,%r15,8), %ymm1         /* A[i]   */
    vmovupd -8(%r13,%r15,8), %ymm0       /* A[i-1] */
    vmovupd 8(%r13,%r15,8), %ymm2        /* A[i+1] */

    /* Sum three vectors */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Multiply by 1/3 */
    vmulpd  %ymm15, %ymm0, %ymm0

    /* Store to B[i .. i+3] */
    vmovupd %ymm0, (%r14,%r15,8)

    addq    $4, %r15
    cmpq    %r15, %r10
    jge     .Lvec_loop_AB

.Lvec_done_AB:
    /* Scalar cleanup for i = max(1, n-4) .. n-2 */
    movq    %r15, %rax
.Lscalar_loop_AB:
    cmpq    %rax, %r11
    jl      .Lscalar_done_AB

    vmovsd  -8(%r13,%rax,8), %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop_AB
.Lscalar_done_AB:

    /* ------------------- Second stencil: A from B ------------------- */
    /* Vectorized loop for i = 1 .. n-5 step 4 */
    movq    $1, %r15
    cmpq    %r15, %r10
    jl      .Lvec_done_BA

.Lvec_loop_BA:
    vmovupd (%r14,%r15,8), %ymm1         /* B[i]   */
    vmovupd -8(%r14,%r15,8), %ymm0       /* B[i-1] */
    vmovupd 8(%r14,%r15,8), %ymm2        /* B[i+1] */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r13,%r15,8)

    addq    $4, %r15
    cmpq    %r15, %r10
    jge     .Lvec_loop_BA

.Lvec_done_BA:
    /* Scalar cleanup for i = max(1, n-4) .. n-2 */
    movq    %r15, %rax
.Lscalar_loop_BA:
    cmpq    %rax, %r11
    jl      .Lscalar_done_BA

    vmovsd  -8(%r14,%rax,8), %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r14,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop_BA
.Lscalar_done_BA:

    /* Decrement tsteps and loop */
    decq    %rbx
    jnz     .Louter

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
