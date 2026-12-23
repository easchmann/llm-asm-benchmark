    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = current row of L, rdx = x, rcx = y
    # r8 = row index, r11 = row stride in bytes
    leaq    0(,%rdi,8), %r11
    xorl    %r8d, %r8d

    .p2align 4
.Ltrmv_row:
    leaq    1(%r8), %r9             # number of entries in this row
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorl    %eax, %eax              # j = 0

    cmpq    $4, %r9
    jb      .Ltrmv_tail_test         # rows of length 1--3 are scalar
    cmpq    $16, %r9
    jae     .Ltrmv_long

    # Short vector row: process groups of four doubles.
    movq    %r9, %r10
    andq    $-4, %r10
    jmp     .Ltrmv_vec4_test

.Ltrmv_long:
    # Four independent accumulators, sixteen doubles per iteration.
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r9, %r10
    andq    $-16, %r10

    .p2align 4
.Ltrmv_vec16:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax,8), %ymm4
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax,8), %ymm4
    vmulpd  96(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %r10, %rax
    jb      .Ltrmv_vec16

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Handle any remaining complete groups of four.
    movq    %r9, %r10
    andq    $-4, %r10

.Ltrmv_vec4_test:
    cmpq    %r10, %rax
    jae     .Ltrmv_reduce

    .p2align 4
.Ltrmv_vec4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Ltrmv_vec4

.Ltrmv_reduce:
    # Reduce the four vector lanes to the low scalar lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltrmv_tail_test:
    cmpq    %r9, %rax
    jae     .Ltrmv_store

    .p2align 4
.Ltrmv_tail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %r9, %rax
    jb      .Ltrmv_tail

.Ltrmv_store:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r11, %rsi              # advance to the next matrix row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Ltrmv_row

    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
