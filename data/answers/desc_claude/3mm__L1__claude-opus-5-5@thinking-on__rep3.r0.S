    .text
    .globl  mm3
    .type   mm3, @function

# Registers used by the MM macro:
#   r10 = M (rows), r11 = N (cols), r12 = K (inner)
#   r13 = A (M x K), r14 = B (K x N), r15 = Cout (M x N)
# Clobbers: rax, rbx, rcx, rdx, rsi, rdi, rbp, r8, ymm0-ymm2

    .macro MM
    xorl    %edx, %edx              # i = 0
    movq    %r13, %rdi              # arow
    movq    %r15, %rsi              # crow
    leaq    (,%r11,8), %rbp         # row stride of B / C in bytes
.Li\@:
    # zero the output row
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.Lz4\@:
    leaq    4(%rax), %r8
    cmpq    %r11, %r8
    ja      .Lzt\@
    vmovupd %ymm2, (%rsi,%rax,8)
    movq    %r8, %rax
    jmp     .Lz4\@
.Lzt\@:
    cmpq    %r11, %rax
    jae     .Lzd\@
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lzt\@
.Lzd\@:
    xorl    %ecx, %ecx              # k = 0
    movq    %r14, %rbx              # brow
.Lk\@:
    vbroadcastsd (%rdi,%rcx,8), %ymm0
    xorl    %eax, %eax              # j = 0
.Lj4\@:
    leaq    4(%rax), %r8
    cmpq    %r11, %r8
    ja      .Ljt\@
    vmulpd  (%rbx,%rax,8), %ymm0, %ymm1
    vaddpd  (%rsi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    movq    %r8, %rax
    jmp     .Lj4\@
.Ljt\@:
    cmpq    %r11, %rax
    jae     .Ljd\@
    vmulsd  (%rbx,%rax,8), %xmm0, %xmm1
    vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ljt\@
.Ljd\@:
    addq    %rbp, %rbx
    incq    %rcx
    cmpq    %r12, %rcx
    jb      .Lk\@
    leaq    (%rdi,%r12,8), %rdi
    addq    %rbp, %rsi
    incq    %rdx
    cmpq    %r10, %rdx
    jb      .Li\@
    .endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # save register arguments
    movq    %rdi, 0(%rsp)           # ni
    movq    %rsi, 8(%rsp)           # nj
    movq    %rdx, 16(%rsp)          # nk
    movq    %rcx, 24(%rsp)          # nl
    movq    %r8,  32(%rsp)          # nm
    movq    %r9,  40(%rsp)          # E
    # stack args: A=120, B=128, F=136, C=144, D=152, G=160 (%rsp)

    # E = A * B : M=ni, N=nj, K=nk
    movq    0(%rsp), %r10
    movq    8(%rsp), %r11
    movq    16(%rsp), %r12
    movq    120(%rsp), %r13
    movq    128(%rsp), %r14
    movq    40(%rsp), %r15
    MM

    # F = C * D : M=nj, N=nl, K=nm
    movq    8(%rsp), %r10
    movq    24(%rsp), %r11
    movq    32(%rsp), %r12
    movq    144(%rsp), %r13
    movq    152(%rsp), %r14
    movq    136(%rsp), %r15
    MM

    # G = E * F : M=ni, N=nl, K=nj
    movq    0(%rsp), %r10
    movq    24(%rsp), %r11
    movq    8(%rsp), %r12
    movq    40(%rsp), %r13
    movq    136(%rsp), %r14
    movq    160(%rsp), %r15
    MM

    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
