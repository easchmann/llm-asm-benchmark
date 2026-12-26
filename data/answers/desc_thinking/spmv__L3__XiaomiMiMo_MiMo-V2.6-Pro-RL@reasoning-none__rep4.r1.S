    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %r9, %r15
    movq    56(%rsp), %rbp
    xorq    %rbx, %rbx

.Lloop_rows:
    cmpq    %r12, %rbx
    jge     .Lend

    movq    (%r14, %rbx, 8), %rax
    movq    8(%r14, %rbx, 8), %rdx
    cmpq    %rdx, %rax
    jge     .Lrow_done

    leaq    (%r8, %rax, 8), %r10
    leaq    (%rcx, %rax, 8), %rsi
    subq    %rax, %rdx

    pxor    %xmm0, %xmm0

    cmpq    $4, %rdx
    jl      .Lup_scalar

    testq   $31, %r10
    jz      .Luv_loop_avx

    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    cmpq    $4, %rdx
    jl      .Lup_scalar

    testq   $31, %r10
    jz      .Luv_loop_avx

    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    cmpq    $4, %rdx
    jl      .Lup_scalar

    testq   $31, %r10
    jz      .Luv_loop_avx

    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    cmpq    $4, %rdx
    jl      .Lup_scalar

.Luv_loop_avx:
    vmovupd (%r10), %ymm2
    vmovupd (%rsi), %ymm1
    vmovapd %ymm2, %ymm3
    vgatherqpd %ymm3, (%r15, %ymm1, 8), %ymm4
    vmulpd  %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm6
    vextractf128 $1, %ymm6, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0

    addq    $32, %r10
    addq    $32, %rsi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Luv_loop_avx

.Lup_scalar:
    vzeroupper
    testq   %rdx, %rdx
    jz      .Lrow_done

.Ls_loop:
    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    jnz     .Ls_loop

.Lrow_done:
    movsd   %xmm0, (%rbp, %rbx, 8)
    incq    %rbx
    jmp     .Lloop_rows

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
