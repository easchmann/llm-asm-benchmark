    .text
    .globl trmv
    .type trmv, @function
trmv:
    # R8 = matrix row stride in bytes (8*n).
    movq    %rdi, %r8
    salq    $3, %r8

    # R9 = current row length k = i+1.
    movl    $1, %r9d

    .p2align 4
.Ltrmv_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # Byte offset 8*j within the row and x.

    movq    %r9, %r10
    shrq    $2, %r10                # Number of four-element vector blocks.
    movq    %r9, %r11
    andq    $3, %r11                # Number of scalar remainder elements.

    testq   %r10, %r10
    jz      .Ltrmv_reduce

    .p2align 4
.Ltrmv_vector:
    vmovupd (%rsi, %rax), %ymm1
    vmovupd (%rdx, %rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rax
    decq    %r10
    jne     .Ltrmv_vector

.Ltrmv_reduce:
    # Add the upper 128 bits to the lower 128 bits.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the two remaining doubles; the total is now in XMM0[63:0].
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r11, %r11
    jz      .Ltrmv_store

    .p2align 4
.Ltrmv_scalar:
    vmovsd  (%rsi, %rax), %xmm1
    vmulsd  (%rdx, %rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    decq    %r11
    jne     .Ltrmv_scalar

.Ltrmv_store:
    vmovsd  %xmm0, (%rcx)

    addq    %r8, %rsi               # Advance to the next matrix row.
    addq    $8, %rcx                # Advance to the next output element.
    incq    %r9                     # Next row has one more valid element.
    decq    %rdi
    jne     .Ltrmv_row

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
