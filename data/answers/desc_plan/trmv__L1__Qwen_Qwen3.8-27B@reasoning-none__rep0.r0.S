    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # %rbx = n * 8 (row stride)
    movq    %r12, %rbx
    salq    $3, %rbx

    xorl    %r10d, %r10d          # i = 0

.Louter_loop:
    cmpl    %r12d, %r10d
    jge     .Lend_outer

    # len = i + 1
    leaq    1(%r10), %r11

    # Set up inner pointers
    movq    %r13, %rax            # ptr into L row
    movq    %r14, %rcx            # ptr into x
    vmovapd .LC_zero, %ymm2       # vector accumulator = 0
    vmovapd .LC_zero, %xmm3       # scalar tail accumulator = 0

    # Vector loop: process 4 doubles at a time
    cmpq    $4, %r11
    jl      .Ltail
.Lvec_loop:
    vmovupd 0(%rax), %ymm0
    vmovupd 0(%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Lvec_loop
    jmp     .Lreduce
.Ltail:
.Ltail_loop:
    movsd   (%rax), %xmm0
    mulsd   (%rcx), %xmm0
    addsd   %xmm0, %xmm3
    addq    $8, %rax
    addq    $8, %rcx
    subq    $1, %r11
    cmpq    $0, %r11
    jg      .Ltail_loop
.Lreduce:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %ymm2, %xmm0   # [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0   # [total, total]
    addsd   %xmm3, %xmm0

    movsd   %xmm0, 0(%r15)

    # Update pointers for next row
    addq    %rbx, %r13
    addq    $8,   %r15
    addq    $1,   %r10
    jmp     .Louter_loop

.Lend_outer:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC_zero:
    .zero 32
    .align 8
