    .section .rodata
    .p2align 3
.LC0:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Two half-steps per time step. */
    addq    %rdi, %rdi

    /* r15 = 8 * n * n, the byte distance between adjacent i-planes. */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step:
    movq    $1, %r8                 /* i = 1 */

.Li_loop:
    movq    $1, %r9                 /* j = 1 */

.Lj_loop:
    /* Form the source and destination line addresses for (i,j,0). */
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax                /* byte offset of (i,j,0) */
    movq    %rax, %r10
    leaq    (%rdx,%r10), %rax       /* source line */
    leaq    (%rcx,%r10), %r14       /* destination line */

    movq    %rax, %rbx
    subq    %r15, %rbx              /* line (i-1,j,0) */
    movq    %rax, %rbp
    addq    %r15, %rbp              /* line (i+1,j,0) */

    movq    %rsi, %r10
    shlq    $3, %r10                /* 8*n, distance between j-lines */
    movq    %rax, %r12
    subq    %r10, %r12              /* line (i,j-1,0) */
    movq    %rax, %r13
    addq    %r10, %r13              /* line (i,j+1,0) */

    /* Vector loop ends at k = 1 + ((n-2) & -4). */
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11

    movq    $1, %r10                /* k = 1 */

.Lvector_test:
    cmpq    %r11, %r10
    jge     .Lscalar_start

    /* ymm0 = four centre values, ymm1 = twice the centre values. */
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1

    /* i-direction second difference. */
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* j-direction second difference. */
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r12,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    /* k-direction second difference. */
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd -8(%rax,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4

    vaddpd  %ymm2, %ymm0, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_test

.Lscalar_start:
    leaq    -1(%rsi), %r11          /* scalar loop stops at k = n-1 */

.Lscalar_test:
    cmpq    %r11, %r10
    jge     .Lrow_done

    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2

    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3

    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4

    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm2, %xmm0, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r10,8)

    incq    %r10
    jmp     .Lscalar_test

.Lrow_done:
    /* r11 is n-1 here, so it is also the i/j loop bound. */
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lj_loop

    incq    %r8
    cmpq    %r11, %r8
    jl      .Li_loop

    /* Exchange source and destination for the next half-step. */
    xchgq   %rdx, %rcx
    decq    %rdi
    jne     .Lhalf_step

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
