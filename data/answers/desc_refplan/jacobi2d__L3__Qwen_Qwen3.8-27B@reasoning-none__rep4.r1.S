    .file   "jacobi2d.S"
    .globl  jacobi2d
    .text
    .p2align 4
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r13
    shlq    $1, %r13

    vbroadcastsd  .LC0(%rip), %ymm15

    movq    %rsi, %rax
    leaq    (%rax, %rax, 4), %r8
    salq    $3, %r8

    movq    %rsi, %r14
    decl    %r14d

.Louter:
    movq    %rdx, %rbx
    leaq    (%rdx, %r8, 1), %r12
    leaq    (%rdx, %r8, 2), %r11
    leaq    (%rcx, %r8, 1), %r10

    movl    $1, %r9d

.Lrow_loop:
    movq    %rsi, %rax
    decl    %rax
    decl    %rax
    andq    $~3, %rax
    addq    $1, %rax

    movl    $1, %edi

.Lvec_loop:
    cmpq    %rax, %rdi
    jge     .Lno_vec

    leaq    (%r12, %rdi, 8), %rax
    vmovupd (%rax), %ymm0
    leaq    -8(%r12, %rdi, 8), %rax
    vmovupd (%rax), %ymm1
    leaq    8(%r12, %rdi, 8), %rax
    vmovupd (%rax), %ymm2
    leaq    (%rbx, %rdi, 8), %rax
    vmovupd (%rax), %ymm3
    leaq    (%r11, %rdi, 8), %rax
    vmovupd (%rax), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    leaq    (%r10, %rdi, 8), %rax
    vmovupd %ymm0, (%rax)

    addl    $4, %edi
    jmp     .Lvec_loop

.Lno_vec:
    movq    %rsi, %rax
    decl    %rax
    decl    %rax

.Lscalar_loop:
    cmpq    %rax, %rdi
    jge     .Lrow_done

    leaq    (%r12, %rdi, 8), %rax
    vmovsd  (%rax), %xmm0
    leaq    -8(%r12, %rdi, 8), %rax
    vmovsd  (%rax), %xmm1
    leaq    8(%r12, %rdi, 8), %rax
    vmovsd  (%rax), %xmm2
    leaq    (%rbx, %rdi, 8), %rax
    vmovsd  (%rax), %xmm3
    leaq    (%r11, %rdi, 8), %rax
    vmovsd  (%rax), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    leaq    (%r10, %rdi, 8), %rax
    vmovsd  %xmm0, (%rax)

    incl    %edi
    jmp     .Lscalar_loop

.Lrow_done:
    addq    %r8, %rbx
    addq    %r8, %r12
    addq    %r8, %r11
    addq    %r8, %r10

    incl    %r9d
    cmpl    %r14d, %r9d
    jl      .Lrow_loop

    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %r13
    jg      .Louter

    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
.LC0:
    .long   0x00000000
    .long   0x3FB9999A
    .align 16
