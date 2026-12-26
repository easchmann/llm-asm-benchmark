    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r15
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    testq   %r15, %r15
    jle     .Lepilogue
    cmpq    $3, %r12
    jl      .Lepilogue

    vbroadcastsd .LC0(%rip), %ymm15

    movq    %r12, %r10
    decq    %r10

.Ltime_loop:
    # ---- PHASE 1: A -> B ----
    movq    $1, %r8
.Lp1_i_loop:
    cmpq    %r10, %r8
    jge     .Lp1_i_done

    movq    %r8, %rax
    incq    %rax
    imulq   %r12, %rax
    imulq   $8, %rax
    movq    %rax, %rbx

    movq    %r8, %rax
    imulq   %r12, %rax
    imulq   $8, %rax
    movq    %rax, %rbp

    movq    %r8, %rax
    decq    %rax
    imulq   %r12, %rax
    imulq   $8, %rax

    leaq    (%r13, %rax), %rdi
    leaq    (%r13, %rbp), %rsi
    leaq    (%r13, %rbx), %rdx
    leaq    (%r14, %rbp), %rcx

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx

    movq    $1, %r9

.Lp1_j_loop:
    movq    %r10, %rax
    subq    $3, %rax
    cmpq    %rax, %r9
    jg      .Lp1_scalar_loop

    vmovupd (%rsi), %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vaddpd  -8(%rsi), %ymm0, %ymm0
    vaddpd  8(%rsi), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    addq    $4, %r9
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx

    cmpq    %r10, %r9
    jbe     .Lp1_j_loop
    jmp     .Lp1_i_done_step

.Lp1_scalar_loop:
    cmpq    %r10, %r9
    ja      .Lp1_i_done_step

    movsd   (%rsi), %xmm0
    addsd   (%rdi), %xmm0
    addsd   (%rdx), %xmm0
    addsd   -8(%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%rcx)

    addq    $1, %r9
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    jmp     .Lp1_scalar_loop

.Lp1_i_done_step:
    incq    %r8
    jmp     .Lp1_i_loop

.Lp1_i_done:

    # ---- PHASE 2: B -> A ----
    movq    $1, %r8
.Lp2_i_loop:
    cmpq    %r10, %r8
    jge     .Lp2_i_done

    movq    %r8, %rax
    incq    %rax
    imulq   %r12, %rax
    imulq   $8, %rax
    movq    %rax, %rbx

    movq    %r8, %rax
    imulq   %r12, %rax
    imulq   $8, %rax
    movq    %rax, %rbp

    movq    %r8, %rax
    decq    %rax
    imulq   %r12, %rax
    imulq   $8, %rax

    leaq    (%r14, %rax), %rdi
    leaq    (%r14, %rbp), %rsi
    leaq    (%r14, %rbx), %rdx
    leaq    (%r13, %rbp), %rcx

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx

    movq    $1, %r9

.Lp2_j_loop:
    movq    %r10, %rax
    subq    $3, %rax
    cmpq    %rax, %r9
    jg      .Lp2_scalar_loop

    vmovupd (%rsi), %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vaddpd  -8(%rsi), %ymm0, %ymm0
    vaddpd  8(%rsi), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    addq    $4, %r9
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx

    cmpq    %r10, %r9
    jbe     .Lp2_j_loop
    jmp     .Lp2_i_done_step

.Lp2_scalar_loop:
    cmpq    %r10, %r9
    ja      .Lp2_i_done_step

    movsd   (%rsi), %xmm0
    addsd   (%rdi), %xmm0
    addsd   (%rdx), %xmm0
    addsd   -8(%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%rcx)

    addq    $1, %r9
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    jmp     .Lp2_scalar_loop

.Lp2_i_done_step:
    incq    %r8
    jmp     .Lp2_i_loop

.Lp2_i_done:

    decq    %r15
    jnz     .Ltime_loop

.Lepilogue:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.2
