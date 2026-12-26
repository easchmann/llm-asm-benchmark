.text
.globl trmv
.type trmv, @function
trmv:
    # RDI = n, RSI = current L row, RDX = x, RCX = current y element
    leaq    (,%rdi,8), %r8        # row stride in bytes: 8*n
    xorl    %r9d, %r9d            # i = 0

.Lrow:
    movq    %rsi, %rax            # cursor into current row of L
    movq    %rdx, %r11            # restart x at x[0]
    leaq    1(%r9), %r10          # number of valid elements: i+1
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0

.Lvector_test:
    cmpq    $4, %r10
    jb      .Lreduce

    vmovupd (%rax), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lvector_test

.Lreduce:
    # Sum all four vector lanes into the low lane of XMM0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    testq   %r10, %r10
    jz      .Lstore

.Lscalar:
    vmovsd  (%rax), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    addq    $8, %r11
    decq    %r10
    jnz     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx)

    addq    %r8, %rsi             # advance to the next matrix row
    addq    $8, %rcx              # advance to y[i+1]
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow

    vzeroupper
    ret
.size trmv, .-trmv

.section .note.GNU-stack,"",@progbits
