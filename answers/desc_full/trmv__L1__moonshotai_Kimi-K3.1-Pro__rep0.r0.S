    .text
    .globl trmv
    .type trmv, @function
    .p2align 4
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y

    movq    %rdi, %r10              # Rows remaining
    leaq    0(,%rdi,8), %r9         # Matrix row stride in bytes
    movq    %rsi, %r8               # Address of current matrix row
    movq    $1, %rsi                # Current row length: i + 1

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # Four-lane accumulator
    movq    %r8, %rax               # Current L element
    movq    %rdx, %r11              # Current x element
    movq    %rsi, %rdi              # Elements remaining in this row

    cmpq    $4, %rdi
    jb      .Lreduce

.Lvector_loop:
    vmovupd (%rax), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvector_loop

.Lreduce:
    # Reduce the four double-precision lanes to one scalar.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rdi, %rdi
    je      .Lstore

.Ltail_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    addq    $8, %r11
    decq    %rdi
    jne     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx                # Advance to y[i+1]
    addq    %r9, %r8                # Advance to matrix row i+1
    incq    %rsi                    # Next row has one more element

    decq    %r10
    jne     .Lrow_loop

    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
