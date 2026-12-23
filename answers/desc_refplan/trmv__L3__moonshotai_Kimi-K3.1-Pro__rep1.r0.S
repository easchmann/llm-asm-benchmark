    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = current row of L, rdx = x, rcx = y
    leaq    (, %rdi, 8), %rax       # row stride in bytes
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    leaq    1(%r8), %r10            # number of used entries: i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # vectorized length, rounded down to 4

    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums
    xorl    %r9d, %r9d              # j = 0

.Lvector_loop:
    cmpq    %r11, %r9
    jge     .Lreduce
    vmovupd (%rsi, %r9, 8), %ymm1
    vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum in low element of xmm0

.Lscalar_loop:
    cmpq    %r10, %r9
    jge     .Lstore
    vmovsd  (%rsi, %r9, 8), %xmm1
    vmulsd  (%rdx, %r9, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx, %r8, 8)
    addq    %rax, %rsi              # advance to the next row of L
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
