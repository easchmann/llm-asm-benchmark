# heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# For t in 0..tsteps-1:
#   interior  B[i,j,k] = A[i,j,k] + 0.125*( D_i A + D_j A + D_k A )
#   interior  A[i,j,k] = B[i,j,k] + 0.125*( D_i B + D_j B + D_k B )
# Boundary elements of A and B are never written.

    .globl  heat3d
    .text
    .p2align 4

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rsi, %r8
    shlq    $3, %r8
    movq    %rsi, %r9
    imulq   %rsi, %r9
    shlq    $3, %r9

.Ltloop:
    movq    %rdx, %r13
    movq    %rcx, %r14
    call    .Lpass

    movq    %rcx, %r13
    movq    %rdx, %r14
    call    .Lpass

    decq    %rdi
    jg      .Ltloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .p2align 4
.Lpass:
    subq    $32, %rsp
    movq    %r14, (%rsp)
    movq    %rsi, %r12
    subq    $2, %r12
    movq    %r12, 8(%rsp)

    movq    $1, %r15

.Lil:
    movq    $1, %rbx

.Ljl:
    movq    %r15, 16(%rsp)
    movq    %rbx, 24(%rsp)

    movq    %r15, %rax
    imulq   %rsi, %rax
    addq    %rbx, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax

    leaq    (%r13,%rax), %r10
    leaq    (%r14,%rax), %rbp

    movq    %r10, %r11
    subq    %r9, %r11
    movq    %r10, %rdx
    addq    %r9, %rdx
    movq    %r10, %rax
    subq    %r8, %rax
    movq    %r10, %rbx
    addq    %r8, %rbx

    movq    8(%rsp), %rcx
    movq    $1, %r12

.Lkl:
    vmovsd  (%r10), %xmm0
    vmovsd  (%r11), %xmm1
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rax), %xmm3
    vmovsd  (%rbx), %xmm4
    vmovsd  -8(%r10), %xmm5
    vmovsd  8(%r10), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    vmovsd  .Lneg6(%rip), %xmm8
    vfmadd231sd %xmm0, %xmm8, %xmm7
    vmovsd  .Lone_eighth(%rip), %xmm8
    vfmadd231sd %xmm7, %xmm8, %xmm0

    vmovsd  %xmm0, (%rbp)

    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rdx
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rbp

    incq    %r12
    cmpq    %rcx, %r12
    jle     .Lkl

    movq    16(%rsp), %r15
    movq    24(%rsp), %rbx
    movq    8(%rsp), %rcx

    incq    %rbx
    cmpq    %rcx, %rbx
    jle     .Ljl

    incq    %r15
    cmpq    %rcx, %r15
    jle     .Lil

    addq    $32, %rsp
    ret

    .section .rodata
    .p2align 3
.Lneg6:
    .double -6.0
.Lone_eighth:
    .double 0.125
