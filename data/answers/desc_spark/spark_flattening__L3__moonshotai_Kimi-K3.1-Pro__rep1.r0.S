    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq    %rdi, %rcx              # outer-loop cell count

    # Each cell occupies 7 * 8 = 56 bytes.
    # r8 initially points to cell j = -1 for i = 0.
    leaq    112(%rsi), %r8

.Louter_loop:
    movq    %r8, %r11               # base of the current cell j
    movl    $3, %r10d               # j = i-1, i, i+1
    movsd   .Lconst_one(%rip), %xmm8 # running minimum

.Linner_loop:
    # If u[j+1] >= u[j-1], the value for j is one.
    movsd   64(%r11), %xmm0         # u[j+1]
    ucomisd -48(%r11), %xmm0        # compare with u[j-1]
    jp      .Lunit_value            # unordered: condition is false
    jae     .Lunit_value

    # d = abs(p[j+1] - p[j-1])
    movsd   88(%r11), %xmm0
    subsd   -24(%r11), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    # denominator = max(abs(p[j+2] - p[j-2]), 1e-99)
    movsd   144(%r11), %xmm1
    subsd   -80(%r11), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    maxsd   .Lconst_tiny(%rip), %xmm1

    # beta = d / denominator
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # z = d / (gamma[j] * p[j])
    movsd   40(%r11), %xmm3
    mulsd   32(%r11), %xmm3
    divsd   %xmm3, %xmm0

    # a = clamp((0.85 - beta) / 0.1, 0, 1)
    movsd   .Lconst_0p85(%rip), %xmm4
    subsd   %xmm2, %xmm4
    mulsd   .Lconst_ten(%rip), %xmm4
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4
    minsd   .Lconst_one(%rip), %xmm4

    # b = min((0.75 - z) / 0.5, 1)
    movsd   .Lconst_0p75(%rip), %xmm6
    subsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm6            # division by 0.5
    minsd   .Lconst_one(%rip), %xmm6

    # value for j = max(a, b)
    maxsd   %xmm6, %xmm4
    jmp     .Lmerge_value

.Lunit_value:
    movsd   .Lconst_one(%rip), %xmm4

.Lmerge_value:
    minsd   %xmm4, %xmm8
    addq    $56, %r11
    decl    %r10d
    jne     .Linner_loop

    movsd   %xmm8, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8                # next i starts at the next j
    decq    %rcx
    jne     .Louter_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lconst_one:
    .double 1.0
.Lconst_0p85:
    .double 0.85
.Lconst_0p75:
    .double 0.75
.Lconst_ten:
    .double 10.0
.Lconst_tiny:
    .double 1.0e-99

    .section .note.GNU-stack,"",@progbits
