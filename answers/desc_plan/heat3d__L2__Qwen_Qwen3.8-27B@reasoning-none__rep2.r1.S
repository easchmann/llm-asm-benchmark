    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r15      /* tsteps */
    movq  %rsi, %r14      /* n */
    movq  %rdx, %r12      /* A */
    movq  %rcx, %r13      /* B */

    /* r10 = 8*n */
    movq  %r14, %rax
    shlq  $3, %rax
    movq  %rax, %r10

    /* r9 = 8*n*n */
    imulq %r14, %r10      /* r10 = 8*n*n */
    movq  %r10, %r9
    movq  %rax, %r10      /* restore r10 = 8*n */

    /* r8 = n - 2 */
    leaq  -2(%r14), %r8

    /* Build 0.125 into ymm15 */
    vzeroupper
    movq  $0x3FC0000000000000, %rax
    movq  %rax, %xmm0
    vmovddup $0, %ymm15, %xmm0

    testq %r15, %r15
    jz    .Lend

.Ltime_loop:
    /* Substep 1: read A (r12), write B (r13) */
    /* i_offset for i=1: (1*n*n + 1*n + 1) * 8 = r9 + r10 + 8 */
    leaq  (%r9, %r10, 1), %r11
    addq  $8, %r11

    movl  $1, %edi
.Li_loop:
    leaq  (%r12, %r11, 1), %rdx
    leaq  (%r13, %r11, 1), %rcx
    movl  $1, %esi
.Lj_loop:
    movq  %rdx, %rbx
    movq  %rcx, %rbp
    movl  $1, %eax
.Lk_loop:
    /* Check if we can do vector (8 elements): r8 >= eax + 7 */
    leaq  7(%rax), %r10
    cmpq  %r10, %r8
    jl    .Lk_scalar

    /* Vector chunk */
    vmovupd (%rbx), %ymm0
    vmovupd (%rbx, %r9, 1), %ymm1
    addq  -%r9, %rax
    vmovupd (%rax), %ymm2
    subq  -%r9, %rax
    movq  %r14, %r10
    shlq  $3, %r10
    vmovupd (%rbx, %r10, 1), %ymm3
    addq  -%r10, %rax
    vmovupd (%rax), %ymm4
    subq  -%r10, %rax
    vmovupd 8(%rbx), %ymm5
    vmovupd -8(%rbx), %ymm6

    vaddpd  %ymm2, %ymm1, %ymm7
    vsubpd  %ymm0, %ymm7, %ymm7
    vsubpd  %ymm0, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm3, %ymm8
    vsubpd  %ymm0, %ymm8, %ymm8
    vsubpd  %ymm0, %ymm8, %ymm8

    vaddpd  %ymm6, %ymm5, %ymm9
    vsubpd  %ymm0, %ymm9, %ymm9
    vsubpd  %ymm0, %ymm9, %ymm9

    vaddpd  %ymm8, %ymm7, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm10

    vmulpd  %ymm15, %ymm10, %ymm10
    vaddpd  %ymm0, %ymm10, %ymm10

    vmovupd %ymm10, (%rbp)

    addq    $64, %rbx
    addq    $64, %rbp
    addl    $8, %eax
    jmp     .Lk_cont

.Lk_scalar:
.Lscalar_inner:
    cmpq    %rax, %r8
    jg      .Lk_done

    movq  %r14, %r10
    shlq  $3, %r10

    movsd   (%rbx), %xmm0
    movsd   (%rbx, %r9, 1), %xmm1
    addq  -%r9, %rax
    movsd   (%rax), %xmm2
    subq  -%r9, %rax
    movsd   (%rbx, %r10, 1), %xmm3
    addq  -%r10, %rax
    movsd   (%rax), %xmm4
    subq  -%r10, %rax
    movsd   8(%rbx), %xmm5
    movsd   -8(%rbx), %xmm6

    addsd   %xmm2, %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1

    addsd   %xmm4, %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3

    addsd   %xmm6, %xmm5
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    /* 0.125 * sum */
    movq    $0x3FC0000000000000, %r10
    movq    %r10, %xmm8
    mulsd   %xmm8, %xmm1

    movsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7
    movsd   %xmm7, (%rbp)

    addq    $8, %rbx
    addq    $8, %rbp
    addl    $1, %eax
    jmp     .Lscalar_inner

.Lk_done:
.Lk_cont:
    cmpq    %rax, %r8
    jle     .Lk_loop

    addl    $1, %esi
    movq  %r14, %r10
    shlq  $3, %r10
    addq    %r10, %rdx
    addq    %r10, %rcx
    cmpq    %r8, %rsi
    jle     .Lj_loop

    addl    $1, %edi
    addq    %r9, %r11
    cmpq    %r8, %rdi
    jle     .Li_loop

    /* Substep 2: swap and repeat */
    movq  %r12, %r10
    movq  %r13, %r12
    movq  %r10, %r13

    leaq  (%r9, %r10, 1), %r11
    addq  $8, %r11
    movl  $1, %edi
.Li_loop2:
    leaq  (%r12, %r11, 1), %rdx
    leaq  (%r13, %r11, 1), %rcx
    movl  $1, %esi
.Lj_loop2:
    movq  %rdx, %rbx
    movq  %rcx, %rbp
    movl  $1, %eax
.Lk_loop2:
    leaq  7(%rax), %r10
    cmpq  %r10, %r8
    jl    .Lk_scalar2
    movq  %r14, %r10
    shlq  $3, %r10
    vmovupd (%rbx), %ymm0
    vmovupd (%rbx, %r9, 1), %ymm1
    addq  -%r9, %rax
    vmovupd (%rax), %ymm2
    subq  -%r9, %rax
    vmovupd (%rbx, %r10, 1), %ymm3
    addq  -%r10, %rax
    vmovupd (%rax), %ymm4
    subq  -%r10, %rax
    vmovupd 8(%rbx), %ymm5
    vmovupd -8(%rbx), %ymm6

    vaddpd  %ymm2, %ymm1, %ymm7
    vsubpd  %ymm0, %ymm7, %ymm7
    vsubpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm3, %ymm8
    vsubpd  %ymm0, %ymm8, %ymm8
    vsubpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm6, %ymm5, %ymm9
    vsubpd  %ymm0, %ymm9, %ymm9
    vsubpd  %ymm0, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm7, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm10
    vmulpd  %ymm15, %ymm10, %ymm10
    vaddpd  %ymm0, %ymm10, %ymm10
    vmovupd %ymm10, (%rbp)

    addq    $64, %rbx
    addq    $64, %rbp
    addl    $8, %eax
    jmp     .Lk_cont2

.Lk_scalar2:
.Lscalar_inner2:
    cmpq    %rax, %r8
    jg      .Lk_done2
    movq  %r14, %r10
    shlq  $3, %r10
    movsd   (%rbx), %xmm0
    movsd   (%rbx, %r9, 1), %xmm1
    addq  -%r9, %rax
    movsd   (%rax), %xmm2
    subq  -%r9, %rax
    movsd   (%rbx, %r10, 1), %xmm3
    addq  -%r10, %rax
    movsd   (%rax), %xmm4
    subq  -%r10, %rax
    movsd   8(%rbx), %xmm5
    movsd   -8(%rbx), %xmm6
    addsd   %xmm2, %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    addsd   %xmm4, %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addsd   %xmm6, %xmm5
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    movq    $0x3FC0000000000000, %r10
    movq    %r10, %xmm8
    mulsd   %xmm8, %xmm1
    movsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7
    movsd   %xmm7, (%rbp)
    addq    $8, %rbx
    addq    $8, %rbp
    addl    $1, %eax
    jmp     .Lscalar_inner2

.Lk_done2:
.Lk_cont2:
    cmpq    %rax, %r8
    jle     .Lk_loop2

    addl    $1, %esi
    movq  %r14, %r10
    shlq  $3, %r10
    addq    %r10, %rdx
    addq    %r10, %rcx
    cmpq    %r8, %rsi
    jle     .Lj_loop2

    addl    $1, %edi
    addq    %r9, %r11
    cmpq    %r8, %rdi
    jle     .Li_loop2

    /* Restore r12, r13 */
    movq  %r13, %r10
    movq  %r12, %r13
    movq  %r10, %r12

    decq  %r15
    vzeroupper
    jnz   .Ltime_loop

.Lend:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d
