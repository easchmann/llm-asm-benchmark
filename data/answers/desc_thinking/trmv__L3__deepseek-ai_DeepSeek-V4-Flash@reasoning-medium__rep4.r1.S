    .text
    .globl trmv
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # n
    xorl    %ebx, %ebx              # i = 0

.Louter:
    cmpq    %r12, %rbx
    jge     .Ldone

    xorpd   %xmm4, %xmm4            # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator

    movq    %rbx, %r11
    imulq   %r12, %r11              # i * n
    leaq    (%rsi, %r11, 8), %r13   # row i
    xorl    %r14d, %r14d            # j = 0
    movq    %rbx, %r15
    subq    $3, %r15                # i - 3

    cmpq    %r15, %r14
    jg      .Lvector_done           # skip vector if j > i-3

.Lvector_loop:
    vmovupd (%r13, %r14, 8), %ymm0
    vmovupd (%rdx, %r14, 8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %r14
    cmpq    %r15, %r14
    jle     .Lvector_loop

.Lvector_done:
    cmpq    %rbx, %r14
    jg      .Lscalar_done

.Lscalar_loop:
    movsd   (%r13, %r14, 8), %xmm0
    movsd   (%rdx, %r14, 8), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm4
    incq    %r14
    cmpq    %rbx, %r14
    jle     .Lscalar_loop

.Lscalar_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    movsd   %xmm4, (%rcx, %rbx, 8)

    incq    %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
