    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # current C row base
    movq    %rcx, %r15          # original A base

    movq    %rsi, %r8
    salq    $3, %r8             # A row stride: 8*m
    movq    %rdi, %r9
    salq    $3, %r9             # C row stride: 8*n

    andq    $-4, %rsi           # vector limit: 4*floor(m/4)
    xorl    %ebx, %ebx          # i = 0
    movq    %r15, %rbp          # base of A row i

.Louter_loop:
    leaq    1(%rbx), %rcx       # inner iteration count: i+1
    movq    %r15, %r10          # base of A row j, initially row 0
    movq    %r14, %r11          # address of C(i,0)

.Linner_loop:
    vxorpd  %ymm2, %ymm2, %ymm2 # dot-product accumulator = 0
    xorl    %edi, %edi          # k = 0

.Lvector_test:
    cmpq    %rsi, %rdi
    jge     .Lreduce

    vmovupd (%rbp,%rdi,8), %ymm3
    vmovupd (%r10,%rdi,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdi
    jmp     .Lvector_test

.Lreduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_test:
    cmpq    %r13, %rdi
    jge     .Lupdate

    vmovsd  (%rbp,%rdi,8), %xmm3
    vmulsd  (%r10,%rdi,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rdi
    jmp     .Lscalar_test

.Lupdate:
    vmulsd  %xmm0, %xmm2, %xmm2 # alpha * dot product
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3 # beta * old C(i,j)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)

    addq    %r8, %r10           # next A row j
    addq    $8, %r11            # next C column
    decq    %rcx
    jnz     .Linner_loop

    addq    %r8, %rbp           # next A row i
    addq    %r9, %r14           # next C row
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
