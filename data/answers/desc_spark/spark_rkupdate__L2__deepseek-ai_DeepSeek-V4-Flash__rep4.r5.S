    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    movsd   .Lone(%rip), %xmm14
    divsd   %xmm1, %xmm14
    movsd   %xmm4, %xmm15
    mulsd   %xmm0, %xmm15

    movsd   %xmm2, (%rsp)
    movsd   %xmm3, 8(%rsp)
    movsd   %xmm15, 16(%rsp)
    movsd   %xmm5, 24(%rsp)
    movsd   %xmm6, 32(%rsp)
    movsd   %xmm14, 40(%rsp)

    xorl    %ebx, %ebx

.Lloop:
    cmpq    %r12, %rbx
    jge     .Lend

    leaq    (%rbx,%rbx,2), %rax
    leaq    (%rax,%rax,2), %rax
    leaq    (%rbx,%rbx,4), %rcx

    movsd   (%r13,%rax,8), %xmm0
    movsd   8(%r13,%rax,8), %xmm1
    movsd   16(%r13,%rax,8), %xmm2
    movsd   24(%r13,%rax,8), %xmm3
    movsd   32(%r13,%rax,8), %xmm4

    movsd   (%r14,%rax,8), %xmm5
    movsd   8(%r14,%rax,8), %xmm6
    movsd   16(%r14,%rax,8), %xmm7
    movsd   24(%r14,%rax,8), %xmm8
    movsd   32(%r14,%rax,8), %xmm9

    movsd   (%r15,%rcx,8), %xmm10
    movsd   8(%r15,%rcx,8), %xmm11
    movsd   16(%r15,%rcx,8), %xmm12
    movsd   24(%r15,%rcx,8), %xmm13
    movsd   32(%r15,%rcx,8), %xmm14

    leaq    5(%rcx), %rdx
    movsd   (%r15,%rdx,8), %xmm15
    movsd   8(%r15,%rdx,8), %xmm2
    movsd   16(%r15,%rdx,8), %xmm3
    movsd   24(%r15,%rdx,8), %xmm4
    movsd   32(%r15,%rdx,8), %xmm5

    subsd   %xmm10, %xmm15
    subsd   %xmm11, %xmm2
    subsd   %xmm12, %xmm3
    subsd   %xmm13, %xmm4
    subsd   %xmm14, %xmm5

    mulsd   40(%rsp), %xmm15
    mulsd   40(%rsp), %xmm2
    mulsd   40(%rsp), %xmm3
    mulsd   40(%rsp), %xmm4
    mulsd   40(%rsp), %xmm5

    movsd   (%rsp), %xmm14
    mulsd   %xmm0, %xmm14
    movsd   8(%rsp), %xmm13
    mulsd   %xmm5, %xmm13
    addsd   %xmm13, %xmm14
    movsd   16(%rsp), %xmm13
    mulsd   %xmm15, %xmm13
    subsd   %xmm13, %xmm14
    maxsd   24(%rsp), %xmm14

    movsd   (%rsp), %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   8(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm13, %xmm1
    movsd   16(%rsp), %xmm13
    mulsd   %xmm2, %xmm13
    subsd   %xmm13, %xmm1

    movsd   (%rsp), %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   8(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm13, %xmm2
    movsd   16(%rsp), %xmm13
    mulsd   %xmm3, %xmm13
    subsd   %xmm13, %xmm2

    movsd   (%rsp), %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   8(%rsp), %xmm3
    mulsd   %xmm5, %xmm3
    mulsd   %xmm8, %xmm3
    addsd   %xmm13, %xmm3
    movsd   16(%rsp), %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm3

    movsd   (%rsp), %xmm13
    mulsd   %xmm4, %xmm13
    movsd   8(%rsp), %xmm4
    mulsd   %xmm9, %xmm4
    addsd   %xmm13, %xmm4
    movsd   16(%rsp), %xmm13
    mulsd   %xmm5, %xmm13
    subsd   %xmm13, %xmm4

    movsd   %xmm1, %xmm10
    divsd   %xmm14, %xmm10
    movsd   %xmm2, %xmm11
    divsd   %xmm14, %xmm11
    movsd   %xmm3, %xmm12
    divsd   %xmm14, %xmm12

    movsd   %xmm4, %xmm13
    divsd   %xmm14, %xmm13
    maxsd   32(%rsp), %xmm13

    movsd   %xmm10, %xmm4
    mulsd   %xmm10, %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm12, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   .Lhalf(%rip), %xmm4

    movsd   %xmm13, %xmm5
    subsd   %xmm4, %xmm5
    maxsd   32(%rsp), %xmm5

    movsd   %xmm14, (%r14,%rax,8)
    movsd   %xmm10, 8(%r14,%rax,8)
    movsd   %xmm11, 16(%r14,%rax,8)
    movsd   %xmm12, 24(%r14,%rax,8)
    movsd   %xmm13, 32(%r14,%rax,8)
    movsd   %xmm5, 40(%r14,%rax,8)

    incq    %rbx
    jmp     .Lloop

.Lend:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lone:  .double 1.0
.Lhalf: .double 0.5

    .size spark_rkupdate, .Lend-spark_rkupdate
