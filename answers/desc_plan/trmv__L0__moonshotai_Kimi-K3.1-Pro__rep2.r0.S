    .text
    .globl trmv
    .type trmv, @function
trmv:
    # Arguments: rdi = n, rsi = L, rdx = x, rcx = y
    leaq    0(,%rdi,8), %r8       # Matrix row stride in bytes: 8*n
    movl    $1, %r9d              # Current row length: i + 1
    movq    %rdi, %rax            # Number of rows remaining

.Ltrmv_row:
    movq    %r9, %r10             # Elements remaining in this row
    xorl    %r11d, %r11d          # Byte offset 8*j
    vxorpd  %ymm0, %ymm0, %ymm0   # Four vector accumulators

.Ltrmv_vector_test:
    cmpq    $4, %r10
    jb      .Ltrmv_reduce

    vmovupd (%rsi,%r11), %ymm1
    vmovupd (%rdx,%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r11
    subq    $4, %r10
    jmp     .Ltrmv_vector_test

.Ltrmv_reduce:
    # Sum the four vector accumulator lanes into xmm0[63:0].
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r10, %r10
    je      .Ltrmv_store

.Ltrmv_tail:
    vmovsd  (%rsi,%r11), %xmm1
    vmulsd  (%rdx,%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r11
    decq    %r10
    jne     .Ltrmv_tail

.Ltrmv_store:
    vmovsd  %xmm0, (%rcx)

    addq    %r8, %rsi             # Advance to the next matrix row
    addq    $8, %rcx              # Advance to the next output element
    incq    %r9                   # Next row has one more valid element
    decq    %rax
    jne     .Ltrmv_row

    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
