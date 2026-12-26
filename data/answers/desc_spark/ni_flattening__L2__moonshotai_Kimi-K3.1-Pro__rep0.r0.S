    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_eta:
    .double 1.0e-99
.LC_085:
    .double 0.85
.LC_01:
    .double 0.1
.LC_075:
    .double 0.75
.LC_05:
    .double 0.5

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
    .p2align 4
ni_flattening:
    # r8 points at the seven doubles belonging to cell i.
    leaq    112(%rsi), %r8
    movapd  .LC_abs_mask(%rip), %xmm7
    movsd   .LC_one(%rip), %xmm6
    xorl    %eax, %eax

.Lloop:
    # The coefficient is one unless u[i+1] < u[i].
    movsd   8(%r8), %xmm0
    ucomisd 64(%r8), %xmm0
    jbe     .Luse_one

    # xmm1 = |p[i+1] - p[i-1]|
    movsd   88(%r8), %xmm1
    subsd   -24(%r8), %xmm1
    andpd   %xmm7, %xmm1

    # xmm0 = max(eta, |p[i+2] - p[i-2]|)
    movsd   144(%r8), %xmm2
    subsd   -80(%r8), %xmm2
    andpd   %xmm7, %xmm2
    movsd   .LC_eta(%rip), %xmm0
    maxsd   %xmm2, %xmm0

    # xmm4 = Z = Delta_p / (gamma[i] * p[i])
    movsd   32(%r8), %xmm3
    mulsd   40(%r8), %xmm3
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4

    # xmm3 = a = max(0, min(1, (0.85 - b) / 0.1))
    divsd   %xmm0, %xmm1
    movsd   .LC_085(%rip), %xmm3
    subsd   %xmm1, %xmm3
    divsd   .LC_01(%rip), %xmm3
    minsd   %xmm6, %xmm3
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm3

    # xmm1 = min(1, (0.75 - Z) / 0.5), then take max(a, xmm1).
    movsd   .LC_075(%rip), %xmm1
    subsd   %xmm4, %xmm1
    divsd   .LC_05(%rip), %xmm1
    minsd   %xmm6, %xmm1
    maxsd   %xmm3, %xmm1
    jmp     .Lstore

.Luse_one:
    movapd  %xmm6, %xmm1

.Lstore:
    movsd   %xmm1, (%rdx,%rax,8)
    addq    $56, %r8
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop
    ret

    .size   ni_flattening, .-ni_flattening
    .section .note.GNU-stack,"",@progbits
