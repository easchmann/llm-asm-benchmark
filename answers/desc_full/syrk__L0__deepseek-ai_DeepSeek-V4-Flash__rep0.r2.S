.globl syrk
.text

syrk:
    # No need to save callee-saved registers since we won't use them.
    # Keep n in %rdi, m in %rsi, alpha in xmm0, beta in xmm1,
    # C in %rdx, A in %rcx.

    subq  $32, %rsp
    movsd %xmm0, 0(%rsp)     # alpha
    movsd %xmm1, 8(%rsp)     # beta

    xorq  %r8, %r8           # i = 0
.Li_loop:
    cmpq  %rdi, %r8
    jge   .Ldone

    movq  %rdi, %rax
    imulq %r8, %rax
    leaq  (%rdx,%rax,8), %r9

    # scale C[i][0..i] by beta
    xorq  %r10, %r10
.Lscale:
    cmpq  %r8, %r10
    jg    .Lk_init
    movsd (%r9,%r10,8), %xmm2
    mulsd 8(%rsp), %xmm2
    movsd %xmm2, (%r9,%r10,8)
    incq  %r10
    jmp   .Lscale

.Lk_init:
    xorq  %r11, %r11
.Lk_loop:
    cmpq  %rsi, %r11
    jge   .Lnext_i

    # xmm2 = alpha * A[i*m + k]
    movq  %rsi, %rax
    imulq %r8, %rax
    addq  %r11, %rax
    movsd (%rcx,%rax,8), %xmm2
    mulsd 0(%rsp), %xmm2

    xorq  %r10, %r10
.Lj_loop:
    cmpq  %r8, %r10
    jg    .Lk_continue

    movq  %rsi, %rax
    imulq %r10, %rax
    addq  %r11, %rax
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3

    movsd (%r9,%r10,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r9,%r10,8)

    incq  %r10
    jmp   .Lj_loop

.Lk_continue:
    incq  %r11
    jmp   .Lk_loop

.Lnext_i:
    incq  %r8
    jmp   .Li_loop

.Ldone:
    addq  $32, %rsp
    ret
