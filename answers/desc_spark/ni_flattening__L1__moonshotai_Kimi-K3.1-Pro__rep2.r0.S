    .text
    .globl ni_flattening
    .type ni_flattening, @function
    .p2align 4
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Point at pressure[i].  Adjacent pressures are 56 bytes apart. */
    leaq    144(%rsi), %r8

    movsd   .LC_one(%rip), %xmm6
    movsd   .LC_085(%rip), %xmm7
    movsd   .LC_010(%rip), %xmm8
    movsd   .LC_075(%rip), %xmm9
    movsd   .LC_050(%rip), %xmm10
    movsd   .LC_tiny(%rip), %xmm11
    pxor    %xmm12, %xmm12
    movapd  .LC_abs_mask(%rip), %xmm13

.Lloop:
    /* d1 = abs(p[i+1] - p[i-1]) */
    movsd   56(%r8), %xmm0
    subsd   -56(%r8), %xmm0
    andpd   %xmm13, %xmm0

    /* d2 = abs(p[i+2] - p[i-2]) */
    movsd   112(%r8), %xmm1
    subsd   -112(%r8), %xmm1
    andpd   %xmm13, %xmm1
    maxsd   %xmm11, %xmm1

    /* b = d1 / max(d2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm0

    /* z = d1 / (gamma[i] * p[i]) */
    movsd   0(%r8), %xmm1
    mulsd   8(%r8), %xmm1
    divsd   %xmm1, %xmm2

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movapd  %xmm7, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm8, %xmm3
    minsd   %xmm6, %xmm3
    maxsd   %xmm12, %xmm3

    /* f = 1 unless u[i+1] < u[i] */
    movapd  %xmm6, %xmm4
    movsd   32(%r8), %xmm5
    ucomisd -24(%r8), %xmm5
    jp      .Lstore                 /* unordered: comparison is false */
    jae     .Lstore

    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movapd  %xmm9, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm10, %xmm4
    minsd   %xmm6, %xmm4
    maxsd   %xmm3, %xmm4

.Lstore:
    minsd   %xmm6, %xmm4
    movsd   %xmm4, (%rdx)

    addq    $8, %rdx
    addq    $56, %r8
    decq    %rdi
    jne     .Lloop

.Lreturn:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_085:
    .double 0.85
.LC_010:
    .double 0.10
.LC_075:
    .double 0.75
.LC_050:
    .double 0.50
.LC_tiny:
    .double 1.0e-99

    .section .note.GNU-stack,"",@progbits
