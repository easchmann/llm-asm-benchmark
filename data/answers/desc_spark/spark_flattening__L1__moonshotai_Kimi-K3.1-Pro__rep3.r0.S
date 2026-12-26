    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # Constant registers.
    movsd   .LC_one(%rip), %xmm6
    movsd   .LC_085(%rip), %xmm7
    movsd   .LC_075(%rip), %xmm8
    movsd   .LC_half(%rip), %xmm9
    movsd   .LC_tiny(%rip), %xmm10
    xorpd   %xmm11, %xmm11

    # xmm13 = 0.85 - 0.75, evaluated as a double-precision subtraction.
    movapd  %xmm7, %xmm13
    subsd   %xmm8, %xmm13

    movdqa  .LC_abs_mask(%rip), %xmm15

    # r9 points to the seven-double record for cell j = i - 1.
    # For i = 0 this is cell -1, whose record starts at q + 2*56.
    leaq    112(%rsi), %r9
    xorl    %ecx, %ecx

.Louter_loop:
    movapd  %xmm6, %xmm0             # m = 1.0
    movq    %r9, %r8
    movl    $3, %r10d

.Linner_loop:
    # Test u[j+1] < u[j-1] by comparing u[j-1] with u[j+1].
    # The unordered case also takes the non-compression path.
    movsd   -48(%r8), %xmm5
    ucomisd 64(%r8), %xmm5
    jbe     .Lnext_j                 # Otherwise f = 1, leaving m unchanged.

    # d1 = abs(p[j+1] - p[j-1])
    movsd   88(%r8), %xmm1
    subsd   -24(%r8), %xmm1
    andpd   %xmm15, %xmm1

    # d2 = abs(p[j+2] - p[j-2])
    movsd   144(%r8), %xmm2
    subsd   -80(%r8), %xmm2
    andpd   %xmm15, %xmm2

    # beta = d1 / max(d2, 1e-99)
    maxsd   %xmm10, %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movapd  %xmm7, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm13, %xmm4
    minsd   %xmm6, %xmm4
    maxsd   %xmm11, %xmm4

    # z = d1 / (gamma[j] * p[j])
    movsd   32(%r8), %xmm2
    mulsd   40(%r8), %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movapd  %xmm8, %xmm2
    subsd   %xmm3, %xmm2
    divsd   %xmm9, %xmm2
    minsd   %xmm6, %xmm2
    maxsd   %xmm2, %xmm4

    # m = min(m, f)
    minsd   %xmm4, %xmm0

.Lnext_j:
    addq    $56, %r8
    decl    %r10d
    jnz     .Linner_loop

    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $56, %r9
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Louter_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_half:
    .double 0.5
.LC_tiny:
    .double 1.0e-99

    .section .note.GNU-stack,"",@progbits
