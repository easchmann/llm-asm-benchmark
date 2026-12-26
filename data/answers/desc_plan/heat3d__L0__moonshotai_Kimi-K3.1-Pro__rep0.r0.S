    .macro STENCIL_VECTOR
    vmovupd  (%rdi), %ymm0
    vmulpd   %ymm14, %ymm0, %ymm1

    /* i-axis contribution. */
    vmovupd  (%rdi,%r12), %ymm2
    vsubpd   %ymm1, %ymm2, %ymm2
    subq     %r12, %rdi
    vmovupd  (%rdi), %ymm4
    addq     %r12, %rdi
    vaddpd   %ymm4, %ymm2, %ymm2
    vmulpd   %ymm15, %ymm2, %ymm2

    /* j-axis contribution. */
    vmovupd  (%rdi,%r13), %ymm3
    vsubpd   %ymm1, %ymm3, %ymm3
    subq     %r13, %rdi
    vmovupd  (%rdi), %ymm4
    addq     %r13, %rdi
    vaddpd   %ymm4, %ymm3, %ymm3
    vmulpd   %ymm15, %ymm3, %ymm3
    vaddpd   %ymm3, %ymm2, %ymm2

    /* k-axis contribution and final center addition. */
    vmovupd  8(%rdi), %ymm3
    vsubpd   %ymm1, %ymm3, %ymm3
    vmovupd  -8(%rdi), %ymm4
    vaddpd   %ymm4, %ymm3, %ymm3
    vmulpd   %ymm15, %ymm3, %ymm3
    vaddpd   %ymm3, %ymm2, %ymm2
    vaddpd   %ymm0, %ymm2, %ymm2

    vmovupd  %ymm2, (%rsi)
    .endm

    .macro STENCIL_SCALAR
    vmovsd   (%rdi), %xmm0
    vmulsd   %xmm14, %xmm0, %xmm1

    /* i-axis contribution. */
    vmovsd   (%rdi,%r12), %xmm2
    vsubsd   %xmm1, %xmm2, %xmm2
    subq     %r12, %rdi
    vmovsd   (%rdi), %xmm4
    addq     %r12, %rdi
    vaddsd   %xmm4, %xmm2, %xmm2
    vmulsd   %xmm15, %xmm2, %xmm2

    /* j-axis contribution. */
    vmovsd   (%rdi,%r13), %xmm3
    vsubsd   %xmm1, %xmm3, %xmm3
    subq     %r13, %rdi
    vmovsd   (%rdi), %xmm4
    addq     %r13, %rdi
    vaddsd   %xmm4, %xmm3, %xmm3
    vmulsd   %xmm15, %xmm3, %xmm3
    vaddsd   %xmm3, %xmm2, %xmm2

    /* k-axis contribution and final center addition. */
    vmovsd   8(%rdi), %xmm3
    vsubsd   %xmm1, %xmm3, %xmm3
    vmovsd   -8(%rdi), %xmm4
    vaddsd   %xmm4, %xmm3, %xmm3
    vmulsd   %xmm15, %xmm3, %xmm3
    vaddsd   %xmm3, %xmm2, %xmm2
    vaddsd   %xmm0, %xmm2, %xmm2

    vmovsd   %xmm2, (%rsi)
    .endm

    .section .rodata
    .p2align 3
.LC_two:
    .double 2.0
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq    %rbp
    pushq    %rbx
    pushq    %r12
    pushq    %r13
    pushq    %r14
    pushq    %r15

    movq     %rdx, %rbx             /* Original A base. */
    movq     %rcx, %rbp             /* Original B base. */
    movq     %rdi, %r14             /* Remaining time steps. */

    leaq     0(,%rsi,8), %r13       /* P = 8*n. */
    movq     %r13, %r12
    imulq    %rsi, %r12             /* S = 8*n*n. */
    leaq     -2(%rsi), %r15         /* m = n-2. */

    vbroadcastsd .LC_two(%rip), %ymm14
    vbroadcastsd .LC_eighth(%rip), %ymm15

    testq    %r14, %r14
    jle      .Lreturn

.Ltime_loop:
    /*
     * First sweep: source A, destination B.
     * Both cursors initially address element (1,1,1).
     */
    leaq     8(%rbx,%r12), %r8
    addq     %r13, %r8
    leaq     8(%rbp,%r12), %r9
    addq     %r13, %r9

    movq     %r15, %rdx             /* i countdown. */
.Lfirst_i_loop:
    movq     %r8, %r10
    movq     %r9, %r11
    movq     %r15, %rcx             /* j countdown. */

.Lfirst_j_loop:
    movq     %r10, %rdi
    movq     %r11, %rsi

    movq     %r15, %rax
    shrq     $2, %rax               /* Number of four-element vectors. */
    jz       .Lfirst_tail

.Lfirst_vector_loop:
    STENCIL_VECTOR
    addq     $32, %rdi
    addq     $32, %rsi
    decq     %rax
    jnz      .Lfirst_vector_loop

.Lfirst_tail:
    movq     %r15, %rax
    andq     $3, %rax
    jz       .Lfirst_row_done

.Lfirst_scalar_loop:
    STENCIL_SCALAR
    addq     $8, %rdi
    addq     $8, %rsi
    decq     %rax
    jnz      .Lfirst_scalar_loop

.Lfirst_row_done:
    addq     %r13, %r10
    addq     %r13, %r11
    decq     %rcx
    jnz      .Lfirst_j_loop

    addq     %r12, %r8
    addq     %r12, %r9
    decq     %rdx
    jnz      .Lfirst_i_loop

    /* Second sweep: source B, destination A. */
    leaq     8(%rbp,%r12), %r8
    addq     %r13, %r8
    leaq     8(%rbx,%r12), %r9
    addq     %r13, %r9

    movq     %r15, %rdx
.Lsecond_i_loop:
    movq     %r8, %r10
    movq     %r9, %r11
    movq     %r15, %rcx

.Lsecond_j_loop:
    movq     %r10, %rdi
    movq     %r11, %rsi

    movq     %r15, %rax
    shrq     $2, %rax
    jz       .Lsecond_tail

.Lsecond_vector_loop:
    STENCIL_VECTOR
    addq     $32, %rdi
    addq     $32, %rsi
    decq     %rax
    jnz      .Lsecond_vector_loop

.Lsecond_tail:
    movq     %r15, %rax
    andq     $3, %rax
    jz       .Lsecond_row_done

.Lsecond_scalar_loop:
    STENCIL_SCALAR
    addq     $8, %rdi
    addq     $8, %rsi
    decq     %rax
    jnz      .Lsecond_scalar_loop

.Lsecond_row_done:
    addq     %r13, %r10
    addq     %r13, %r11
    decq     %rcx
    jnz      .Lsecond_j_loop

    addq     %r12, %r8
    addq     %r12, %r9
    decq     %rdx
    jnz      .Lsecond_i_loop

    decq     %r14
    jnz      .Ltime_loop

.Lreturn:
    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    popq     %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
