    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d              /* i = 0 */

.Ltrmv_row:
    leaq    1(%r8), %r10            /* r10 = i + 1 */
    movq    %r10, %r11
    andq    $-4, %r11               /* vectorized column count */

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r9d, %r9d              /* j = 0 */

.Ltrmv_vector:
    cmpq    %r11, %r9
    jge     .Ltrmv_reduce

    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Ltrmv_vector

.Ltrmv_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltrmv_scalar:
    cmpq    %r10, %r9
    jge     .Ltrmv_store

    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r9
    jmp     .Ltrmv_scalar

.Ltrmv_store:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    leaq    (%rsi,%rdi,8), %rsi     /* advance L by one row */
    cmpq    %rdi, %r8
    jl      .Ltrmv_row

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
