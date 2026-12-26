    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %r9, %rbx
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %r8, %r15

    movq    %rdi, %r10
    movq    %rdi, %r12
    andq    $-4, %r12
    shlq    $3, %r12
    shlq    $3, %rdi

.Lrow_loop:
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vbroadcastsd (%r15), %ymm3

.Lvector_test:
    cmpq    %r12, %rax
    jae     .Lreduce

    vmovupd (%rbx,%rax), %ymm1
    vmovupd (%rcx,%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r14,%rax), %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax)

    addq    $32, %rax
    jmp     .Lvector_test

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_test:
    cmpq    %rdi, %rax
    jae     .Lrow_finish

    vmovsd  (%rbx,%rax), %xmm1
    vmovsd  (%rcx,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r14,%rax), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax)

    addq    $8, %rax
    jmp     .Ltail_test

.Lrow_finish:
    vmovsd  (%r13), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)

    addq    %rdi, %rbx
    addq    $8, %r13
    addq    $8, %r15
    decq    %r10
    jnz     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
