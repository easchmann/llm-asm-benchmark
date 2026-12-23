    .text
    .p2align 4
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    movq    %rdi, %rcx              # loop counter
    movq    %rsi, %r8               # cell i-1; advances by 56 bytes
    movapd  %xmm0, %xmm15           # preserve tiny
    movsd   .LC_dbl_max(%rip), %xmm14

.Lcell_loop:
    movapd  %xmm14, %xmm1           # minp = DBL_MAX
    movapd  %xmm14, %xmm2           # minc = DBL_MAX

    # Left neighbor: pressure and sound speed.
    movsd   0(%r8), %xmm3           # density
    movapd  %xmm15, %xmm4
    maxsd   %xmm3, %xmm4            # max(tiny, density)
    movsd   40(%r8), %xmm3          # gamma
    mulsd   32(%r8), %xmm3          # gamma * pressure
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   32(%r8), %xmm1
    minsd   %xmm3, %xmm2

    # Center cell.
    movsd   56(%r8), %xmm3
    movapd  %xmm15, %xmm4
    maxsd   %xmm3, %xmm4
    movsd   96(%r8), %xmm3
    mulsd   88(%r8), %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   88(%r8), %xmm1
    minsd   %xmm3, %xmm2

    # Right neighbor.
    movsd   112(%r8), %xmm3
    movapd  %xmm15, %xmm4
    maxsd   %xmm3, %xmm4
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   144(%r8), %xmm1
    minsd   %xmm3, %xmm2

    # divv = 0.5 * (v_x(i+1) - v_x(i-1))
    movsd   120(%r8), %xmm3
    subsd   8(%r8), %xmm3
    mulsd   .LC_half(%rip), %xmm3

    # gradp = abs(0.5 * (p(i+1) - p(i-1)))
    movsd   144(%r8), %xmm4
    subsd   32(%r8), %xmm4
    mulsd   .LC_half(%rip), %xmm4
    andpd   .LC_abs_mask(%rip), %xmm4

    # First condition: gradp >= 0.5 * minp.
    movsd   .LC_half(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    xorl    %eax, %eax              # provisional result: 0
    comisd  %xmm5, %xmm4
    jb      .Lstore_shock            # below or unordered

    # Second condition: -(0.1 * minc) >= divv.
    movsd   .LC_tenth(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    xorpd   .LC_sign_mask(%rip), %xmm6
    comisd  %xmm3, %xmm6
    jb      .Lstore_shock            # below or unordered
    movl    $1, %eax

.Lstore_shock:
    movq    %rax, (%rdx)
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rcx
    jne     .Lcell_loop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.LC_dbl_max:
    .quad   0x7fefffffffffffff
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1

    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_sign_mask:
    .quad   0x8000000000000000
    .quad   0

    .section .note.GNU-stack,"",@progbits
