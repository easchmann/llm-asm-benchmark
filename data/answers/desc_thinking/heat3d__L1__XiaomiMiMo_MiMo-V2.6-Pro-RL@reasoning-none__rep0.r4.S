    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    movabsq $0x3FC0000000000000, %rax
    movq    %rax, (%rsp)

    /* r12 = tsteps, r13 = n, r14 = 8n, r15 = 8n^2, rbx = n-2 */
    /* rbp = src, r11 = dst */
    movq    %rdi, %r12
    movq    %rsi, %r13
    leaq    (%rsi,%rsi), %r14
    shl     $2, %r14
    movq    %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15
    movq    %rsi, %rbx
    decq    %rbx
    decq    %rbx
    movq    %rdx, %rbp
    movq    %rcx, %r11

    vbroadcastsd (%rsp), %ymm15

    /* r10 = n-5: last k that fits a 4-wide vector */
    movq    %rbx, %r10
    subq    $3, %r10

.Ltime_loop:
    testq   %r12, %r12
    jz      .Ldone

    movq    $1, %r8

.Li_loop:
    cmpq    %rbx, %r8
    jg      .Li_done

    movq    $1, %r9

.Lj_loop:
    cmpq    %rbx, %r9
    jg      .Lj_done

    /* offset = i*8n^2 + j*8n */
    movq    %r8, %rax
    imul    %r15, %rax
    movq    %r9, %rdx
    imul    %r14, %rdx
    addq    %rdx, %rax

    leaq    (%rbp,%rax), %rdi
    leaq    (%r11,%rax), %rsi

    movq    $1, %rcx

.Lk_vec:
    cmpq    %r10, %rcx
    jg      .Lk_scalar

    leaq    (%rdi,%rcx,8), %rdx

    vmovupd (%rdx), %ymm0
    vmovupd 8(%rdx), %ymm1
    vmovupd -8(%rdx), %ymm2
    vmovupd (%rdx,%r14), %ymm3
    vmovupd -8(%r14,%rdx), %ymm4
    vmovupd (%rdx,%r15), %ymm5
    vmovupd -8(%r15,%rdx), %ymm6

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm7

    vaddpd  %ymm0, %ymm0, %ymm8
    vaddpd  %ymm8, %ymm8, %ymm9
    vaddpd  %ymm8, %ymm9, %ymm10

    vsubpd  %ymm10, %ymm7, %ymm7
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lk_vec

.Lk_scalar:
    cmpq    %rbx, %rcx
    jg      .Lk_done

    leaq    (%rdi,%rcx,8), %rdx

    vmovsd  (%rdx), %xmm0
    vmovsd  8(%rdx), %xmm1
    vmovsd  -8(%rdx), %xmm2
    vmovsd  (%rdx,%r14), %xmm3
    vmovsd  -8(%r14,%rdx), %xmm4
    vmovsd  (%rdx,%r15), %xmm5
    vmovsd  -8(%r15,%rdx), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    vaddsd  %xmm0, %xmm0, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm10

    vsubsd  %xmm10, %xmm7, %xmm7
    vmulsd  (%rsp), %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    vmovsd  %xmm7, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lk_scalar

.Lk_done:
    incq    %r9
    jmp     .Lj_loop

.Lj_done:
    incq    %r8
    jmp     .Li_loop

.Li_done:
    decq    %r12
    movq    %rbp, %rax
    movq    %r11, %rbp
    movq    %rax, %r11
    jmp     .Ltime_loop

.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d
