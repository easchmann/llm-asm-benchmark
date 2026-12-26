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

    movq    56(%rsp), %rbx        # y

    testq   %rdi, %rdi
    jle     .Lend

    xorq    %r10, %r10            # i

.Lrow:
    movq    %r10, %r11
    addq    %r11, %r11
    movq    (%rdx, %r11, 8), %r11 # k_start
    leaq    1(%r10), %r12
    addq    %r12, %r12
    movq    (%rdx, %r12, 8), %r12 # k_end

    vxorpd  %ymm1, %ymm1, %ymm1   # acc (scalar lane 0 used)

    movq    %r12, %r13
    subq    %r11, %r13            # count
    jle     .Lstore

    movq    %r11, %rax            # k

.Livec:
    cmpq    $4, %r13
    jl      .Lsc

    vmovq   (%rcx, %rax, 8), %xmm2
    vpinsrq $1, 8(%rcx, %rax, 8), %xmm2, %xmm2
    vmovq   16(%rcx, %rax, 8), %xmm3
    vpinsrq $1, 24(%rcx, %rax, 8), %xmm3, %xmm3
    vinserti128 $1, %xmm3, %ymm2, %ymm2

    vpcmpeqd %ymm9, %ymm9, %ymm9
    vxorpd  %ymm8, %ymm8, %ymm8
    vgatherqpd %ymm8, (%r9, %ymm2, 8), %ymm9

    vmovupd (%r8, %rax, 8), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm8

    vextractf128 $1, %ymm8, %xmm3
    vaddpd  %xmm3, %xmm8, %xmm8
    movhlps %xmm8, %xmm3
    addsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm1

    addq    $4, %rax
    subq    $4, %r13
    jmp     .Livec

.Lsc:
    testq   %r13, %r13
    jle     .Lstore

.Lsc_loop:
    movsd   (%r8, %rax, 8), %xmm2
    movq    (%rcx, %rax, 8), %rbp
    movsd   (%r9, %rbp, 8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    decq    %r13
    jg      .Lsc_loop

.Lstore:
    movsd   %xmm1, (%rbx, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
