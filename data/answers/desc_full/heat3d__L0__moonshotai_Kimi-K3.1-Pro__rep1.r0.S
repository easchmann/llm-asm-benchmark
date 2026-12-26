.section .rodata
.p2align 3
.Lheat_two:
    .quad 0x4000000000000000       /* 2.0 */
.Lheat_eighth:
    .quad 0x3fc0000000000000       /* 0.125 */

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

    movq    %rdi, %r15             /* time steps remaining */
    movq    %rsi, %r12             /* n */
    movq    %rdx, %r13             /* source: initially A */
    movq    %rcx, %r14             /* destination: initially B */

    vbroadcastsd .Lheat_eighth(%rip), %ymm15
    vbroadcastsd .Lheat_two(%rip), %ymm14

    leaq    0(,%r12,8), %r8        /* row stride: 8*n bytes */
    movq    %r8, %r9
    imulq   %r12, %r9              /* plane stride: 8*n*n bytes */
    movq    %r8, %r10
    negq    %r10                   /* negative row stride */
    movq    %r9, %r11
    negq    %r11                   /* negative plane stride */
    leaq    -2(%r12), %rbx         /* interior extent in each dimension */

.Ltime_loop:
    movl    $2, %r12d              /* A->B, then B->A */

.Lhalf_step:
    /* Start at (i,j,k) = (1,1,1). */
    movq    %r13, %rsi
    addq    %r9, %rsi
    addq    %r8, %rsi
    addq    $8, %rsi

    movq    %r14, %rdi
    addq    %r9, %rdi
    addq    %r8, %rdi
    addq    $8, %rdi

    movq    %rbx, %rbp             /* i count */

.Li_loop:
    movq    %rbx, %rcx             /* j count */

.Lj_loop:
    movq    %rbx, %rdx             /* k values remaining */
    cmpq    $4, %rdx
    jb      .Ltail_test

.Lvector_loop:
    /* ymm0 = center, ymm1 = 2*center. */
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm1

    /* i-direction term. */
    vmovupd (%rsi,%r9), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rsi,%r11), %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2

    /* j-direction term. */
    vmovupd (%rsi,%r8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rsi,%r10), %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    /* k-direction term. */
    vmovupd 8(%rsi), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd -8(%rsi), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4

    /* Preserve the expression's addition order. */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lvector_loop

.Ltail_test:
    testq   %rdx, %rdx
    je      .Lk_done

.Ltail_loop:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm1

    vmovsd  (%rsi,%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rsi,%r11), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    vmovsd  (%rsi,%r8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rsi,%r10), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    vmovsd  8(%rsi), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rsi), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .Ltail_loop

.Lk_done:
    /*
     * The k loop leaves the pointers at k=n-1.  Advancing two
     * doubles reaches (i,j+1,1).
     */
    addq    $16, %rsi
    addq    $16, %rdi
    decq    %rcx
    jnz     .Lj_loop

    /* After the last j, advance to (i+1,1,1). */
    addq    %r8, %rsi
    addq    %r8, %rsi
    addq    %r8, %rdi
    addq    %r8, %rdi
    decq    %rbp
    jnz     .Li_loop

    xchgq   %r13, %r14             /* swap source and destination */
    decq    %r12
    jnz     .Lhalf_step

    decq    %r15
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
