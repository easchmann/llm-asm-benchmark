    .section .rodata
    .p2align 3
.LHeat3dEighth:
    .double 0.125
.LHeat3dTwo:
    .double 2.0

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .LHeat3dDone
    cmpq    $3, %rsi
    jl      .LHeat3dDone

    /* RDI = current source, RBP = current destination. */
    movq    %rdi, %r12              /* time steps remaining */
    movq    %rdx, %rdi              /* initially A -> B */
    movq    %rcx, %rbp

    /* m = n - 2, Sj = 8*n, Si = 8*n*n. */
    movq    %rsi, %r14
    subq    $2, %r14
    movq    %rsi, %rax
    salq    $3, %rsi
    imulq   %rax, %rax
    salq    $3, %rax
    movq    %rax, %r13

    /* k_tail = 1 + 4*floor(m/4). */
    movq    %r14, %rbx
    andq    $-4, %rbx
    incq    %rbx

    vbroadcastsd .LHeat3dEighth(%rip), %ymm14
    vbroadcastsd .LHeat3dTwo(%rip), %ymm15

.LHeat3dTimeLoop:
    movq    $2, %r15                /* two sweeps per time step */

.LHeat3dSweepLoop:
    movq    $1, %r10                /* i = 1 */

.LHeat3dILoop:
    /* p = source + i*Si + Sj; q = destination + i*Si + Sj. */
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    leaq    (%rdi,%rax), %r8
    leaq    (%rbp,%rax), %r9

    movq    $1, %r11                /* j = 1 */

.LHeat3dJLoop:
    leaq    8(%r8), %rax            /* source center at k = 1 */
    leaq    8(%r9), %rdx            /* destination at k = 1 */
    movq    $1, %rcx                /* k = 1 */

    cmpq    %rbx, %rcx
    jge     .LHeat3dScalarCheck

.LHeat3dVectorLoop:
    /* YMM0 = c, YMM1 = 2*c. */
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm1

    /* 0.125 * (A[i+1] - 2*c + A[i-1]). */
    vmovupd (%rax,%r13), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    subq    %r13, %rax
    vaddpd  (%rax), %ymm2, %ymm2
    addq    %r13, %rax
    vmulpd  %ymm14, %ymm2, %ymm2

    /* Add 0.125 * (A[j+1] - 2*c + A[j-1]). */
    vmovupd (%rax,%rsi), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    subq    %rsi, %rax
    vaddpd  (%rax), %ymm3, %ymm3
    addq    %rsi, %rax
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    /* Add 0.125 * (A[k+1] - 2*c + A[k-1]), then add c. */
    vmovupd 8(%rax), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  -8(%rax), %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2

    vmovupd %ymm2, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    addq    $4, %rcx
    cmpq    %rbx, %rcx
    jl      .LHeat3dVectorLoop

.LHeat3dScalarCheck:
    cmpq    %r14, %rcx
    jg      .LHeat3dRowDone

.LHeat3dScalarLoop:
    /* XMM0 = c, XMM1 = 2*c. */
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1

    vmovsd  (%rax,%r13), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    subq    %r13, %rax
    vaddsd  (%rax), %xmm2, %xmm2
    addq    %r13, %rax
    vmulsd  %xmm14, %xmm2, %xmm2

    vmovsd  (%rax,%rsi), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    subq    %rsi, %rax
    vaddsd  (%rax), %xmm3, %xmm3
    addq    %rsi, %rax
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  8(%rax), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  -8(%rax), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2

    vmovsd  %xmm2, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    incq    %rcx
    cmpq    %r14, %rcx
    jle     .LHeat3dScalarLoop

.LHeat3dRowDone:
    incq    %r11
    addq    %rsi, %r8
    addq    %rsi, %r9
    cmpq    %r14, %r11
    jle     .LHeat3dJLoop

    incq    %r10
    cmpq    %r14, %r10
    jle     .LHeat3dILoop

    /* Exchange source and destination after each complete sweep. */
    xchgq   %rdi, %rbp
    decq    %r15
    jnz     .LHeat3dSweepLoop

    decq    %r12
    jnz     .LHeat3dTimeLoop

.LHeat3dDone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
