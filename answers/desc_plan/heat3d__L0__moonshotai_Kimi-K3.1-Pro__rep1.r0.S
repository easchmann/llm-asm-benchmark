    .section .rodata
    .p2align 3
.LC_two:
    .double 2.0
.LC_eighth:
    .double 0.125

    /*
     * One complete stencil pass.
     *
     * rbp = plane stride, rbx = row stride, r13 = interior extent.
     * rdi = -plane stride and rsi = -row stride during the pass.
     */
    .macro HEAT_PASS src, dst
    leaq    8(\src,%rbp,1), %r8
    addq    %rbx, %r8
    leaq    8(\dst,%rbp,1), %r9
    addq    %rbx, %r9

    movq    %rbp, %rdi
    negq    %rdi
    movq    %rbx, %rsi
    negq    %rsi

    movq    %r13, %r10
.Lheat_i_loop\@:
    movq    %r13, %r11
.Lheat_j_loop\@:
    movq    %r8, %rax
    movq    %r9, %rdx

    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lheat_tail_setup\@

.Lheat_vector_loop\@:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm1

    /* i-direction contribution */
    vmovupd (%rax,%rbp,1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rax,%rdi,1), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm3

    /* j-direction contribution */
    vmovupd (%rax,%rbx,1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rax,%rsi,1), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    /* k-direction contribution and center */
    vmovupd 8(%rax), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd -8(%rax), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3

    vmovupd %ymm3, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lheat_vector_loop\@

.Lheat_tail_setup\@:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lheat_row_done\@

.Lheat_scalar_loop\@:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm1

    /* i-direction contribution */
    vmovsd  (%rax,%rbp,1), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rax,%rdi,1), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm3

    /* j-direction contribution */
    vmovsd  (%rax,%rbx,1), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rax,%rsi,1), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3

    /* k-direction contribution and center */
    vmovsd  8(%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%rax), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3

    vmovsd  %xmm3, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lheat_scalar_loop\@

.Lheat_row_done\@:
    addq    %rbx, %r8
    addq    %rbx, %r9
    decq    %r11
    jnz     .Lheat_j_loop\@

    /* Remove the accumulated j displacement and advance one plane. */
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %rbp, %r8
    subq    %rax, %r8
    addq    %rbp, %r9
    subq    %rax, %r9

    decq    %r10
    jnz     .Lheat_i_loop\@
    .endm

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* remaining time steps */
    movq    %rsi, %r13
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* B */

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* row stride = 8*n */
    movq    %rbx, %rbp
    imulq   %rsi, %rbp              /* plane stride = 8*n*n */
    subq    $2, %r13                /* interior extent m = n-2 */

    vbroadcastsd .LC_two(%rip), %ymm14
    vbroadcastsd .LC_eighth(%rip), %ymm15

.Lheat_time_loop:
    HEAT_PASS %r14, %r15            /* A -> B */
    HEAT_PASS %r15, %r14            /* B -> A */

    decq    %r12
    jnz     .Lheat_time_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
