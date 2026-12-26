    .text
    .globl trmv
    .type trmv, @function
trmv:
    /* r8 = current row of L, r11 = row stride in bytes */
    movq    %rsi, %r8
    movq    %rdi, %r11
    salq    $3, %r11

    /* rax = i */
    xorl    %eax, %eax

.Lrow:
    /* r10 = m = i + 1, rsi = k = m rounded down to a multiple of 4 */
    leaq    1(%rax), %r10
    movq    %r10, %rsi
    andq    $-4, %rsi

    /* r9 = j, and clear the four-lane accumulator */
    xorl    %r9d, %r9d
    vxorpd  %ymm0, %ymm0, %ymm0

.Lvector_loop:
    cmpq    %rsi, %r9
    jge     .Lreduce

    vmovupd (%rdx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    /* Sum the four accumulator lanes into the low double of xmm0. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %r10, %r9
    jge     .Lstore

    vmovsd  (%rdx,%r9,8), %xmm1
    vmulsd  (%r8,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %r9
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jge     .Ldone

    addq    %r11, %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
