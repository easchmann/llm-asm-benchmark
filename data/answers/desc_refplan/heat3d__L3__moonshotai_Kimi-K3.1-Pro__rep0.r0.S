    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = number of half-steps, r15 = 8*n*n. */
    addq    %rdi, %rdi
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step:
    movq    $1, %r8                 /* i = 1 */

.Li_loop:
    movq    $1, %r9                 /* j = 1 */

.Lj_loop:
    /* Form the source and destination pointers for line (i,j,0). */
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax              /* (i*n + j)*n */
    movq    %rax, %r11
    leaq    (%rdx,%rax,8), %rax     /* source line */
    leaq    (%rcx,%r11,8), %r14     /* destination line */

    /* Neighbouring lines in the i and j directions. */
    movq    %rax, %rbx
    subq    %r15, %rbx              /* line (i-1,j,0) */
    leaq    (%rax,%r15,1), %rbp     /* line (i+1,j,0) */

    movq    %rsi, %r11
    shlq    $3, %r11                /* 8*n */
    movq    %rax, %r12
    subq    %r11, %r12              /* line (i,j-1,0) */
    leaq    (%rax,%r11,1), %r13     /* line (i,j+1,0) */

    movq    $1, %r10                /* k = 1 */

    /* Vector end: 1 + ((n-2) & -4). */
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11
    cmpq    %r11, %r10
    jge     .Lscalar_prep

.Lvector_loop:
    /* ymm0 = centre, ymm5 = twice the centre. */
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm5

    /* Second difference along i. */
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm5, %ymm1, %ymm1
    vmovupd (%rbx,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Second difference along j. */
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* Second difference along k. */
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd  %ymm5, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    /* centre + 0.125*d_i + 0.125*d_j + 0.125*d_k */
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lvector_loop

.Lscalar_prep:
    leaq    -1(%rsi), %r11          /* scalar loop bound: n-1 */
    cmpq    %r11, %r10
    jge     .Lline_done

.Lscalar_loop:
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm5

    vmovsd  (%rbp,%r10,8), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%rbx,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%r12,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm5, %xmm3, %xmm3
    vmovsd  -8(%rax,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      .Lscalar_loop

.Lline_done:
    /* r11 still holds n-1. */
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lj_loop

    incq    %r8
    cmpq    %r11, %r8
    jl      .Li_loop

    /* Exchange source and destination for the next half-step. */
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
