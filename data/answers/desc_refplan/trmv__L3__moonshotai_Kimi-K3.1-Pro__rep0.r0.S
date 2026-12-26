    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d                  # i = 0

.Lrow_loop:
    leaq    1(%r8), %r10                # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11                   # r11 = (i + 1) rounded down to 4

    vxorpd  %ymm0, %ymm0, %ymm0         # four partial sums
    xorl    %r9d, %r9d                  # j = 0
    testq   %r11, %r11
    je      .Lreduce

.Lvector_loop:
    vmovupd (%rsi, %r9, 8), %ymm1
    vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         # scalar sum in low half of xmm0

.Lscalar_loop:
    cmpq    %r10, %r9
    jae     .Lstore_row
    vmovsd  (%rsi, %r9, 8), %xmm1
    vmulsd  (%rdx, %r9, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_loop

.Lstore_row:
    vmovsd  %xmm0, (%rcx, %r8, 8)       # y[i] = sum
    leaq    (%rsi, %rdi, 8), %rsi       # advance L by one row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
