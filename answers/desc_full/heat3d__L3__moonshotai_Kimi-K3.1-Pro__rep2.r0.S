    .section .rodata
    .p2align 3
.Lheat_eighth:
    .double 0.125
.Lheat_quarter:
    .double 0.25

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

    /* r8 = row stride in bytes, r9 = plane stride in bytes. */
    movq    %rsi, %r8
    shlq    $3, %r8
    movq    %rsi, %r9
    imulq   %rsi, %r9
    shlq    $3, %r9

    /* Number of interior points along each axis. */
    leaq    -2(%rsi), %r10

    /* Negative strides for the preceding row and plane. */
    movq    %r8, %r14
    negq    %r14
    movq    %r9, %r15
    negq    %r15

    /* Adjustment from the end of one plane's rows to the next plane. */
    movq    %r8, %r11
    addq    %r8, %r11

    vbroadcastsd .Lheat_eighth(%rip), %ymm2
    vbroadcastsd .Lheat_quarter(%rip), %ymm3

.Ltime_loop:
    /* Two sweeps per time step: A -> B, then B -> A. */
    movl    $2, %esi

.Lsweep:
    /* Start at (i,j,k) = (1,1,1). */
    leaq    8(%rdx,%r9), %r12
    addq    %r8, %r12
    leaq    8(%rcx,%r9), %r13
    addq    %r8, %r13

    movq    %r10, %rbx              /* i count */
.Li_loop:
    movq    %r10, %rbp              /* j count */
.Lj_loop:
    movq    %r10, %rax              /* remaining k points */

.Lk_test:
    cmpq    $4, %rax
    jb      .Lk_tail

    /*
       For C = source center and S = sum of its six neighbors,
       destination = C + 0.125*(S - 6*C)
                   = 0.25*C + 0.125*S.
    */
    vmovupd (%r12), %ymm0
    vmovupd -8(%r12), %ymm1
    vaddpd  8(%r12), %ymm1, %ymm1
    vaddpd  (%r12,%r14), %ymm1, %ymm1
    vaddpd  (%r12,%r8), %ymm1, %ymm1
    vaddpd  (%r12,%r15), %ymm1, %ymm1
    vaddpd  (%r12,%r9), %ymm1, %ymm1
    vmulpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rax
    jmp     .Lk_test

.Lk_tail:
    testq   %rax, %rax
    jz      .Lrow_done

    vmovsd  (%r12), %xmm0
    vmovsd  -8(%r12), %xmm1
    vaddsd  8(%r12), %xmm1, %xmm1
    vaddsd  (%r12,%r14), %xmm1, %xmm1
    vaddsd  (%r12,%r8), %xmm1, %xmm1
    vaddsd  (%r12,%r15), %xmm1, %xmm1
    vaddsd  (%r12,%r9), %xmm1, %xmm1
    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    decq    %rax
    jmp     .Lk_tail

.Lrow_done:
    /* Skip the two boundary elements between adjacent interior rows. */
    addq    $16, %r12
    addq    $16, %r13
    decq    %rbp
    jnz     .Lj_loop

    /* Advance to (i+1,1,1). */
    addq    %r11, %r12
    addq    %r11, %r13
    decq    %rbx
    jnz     .Li_loop

    /* Exchange source and destination for the next half-step. */
    xchgq   %rdx, %rcx
    decq    %rsi
    jnz     .Lsweep

    decq    %rdi
    jnz     .Ltime_loop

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
