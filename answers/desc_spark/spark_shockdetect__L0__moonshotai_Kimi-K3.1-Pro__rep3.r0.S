        .section .rodata
        .p2align 3
.LC_half:
        .double 0.5
.LC_tenth:
        .double 0.1
.LC_dbl_max:
        .quad   0x7fefffffffffffff

        .p2align 4
.LC_abs_mask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_sign_mask:
        .quad   0x8000000000000000, 0x8000000000000000

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
        # r8 points to cell i-1; initially this is cell -1 at q[0].
        movq    %rsi, %r8
        movsd   .LC_half(%rip), %xmm6
        movsd   .LC_tenth(%rip), %xmm7
        movsd   .LC_dbl_max(%rip), %xmm8

        testq   %rdi, %rdi
        jle     .Lreturn

        .p2align 4
.Lcell_loop:
        movapd  %xmm8, %xmm1             # minp = DBL_MAX
        movapd  %xmm8, %xmm2             # minc = DBL_MAX
        movq    %r8, %rax
        movl    $3, %ecx

.Lneighbour_loop:
        movsd   32(%rax), %xmm3          # p = Q(ii, PRES)
        movsd   40(%rax), %xmm4          # Q(ii, GAMC)
        mulsd   %xmm3, %xmm4             # gamma * p

        movsd   (%rax), %xmm5            # r = Q(ii, DENS)
        maxsd   %xmm0, %xmm5             # r > tiny ? r : tiny
        divsd   %xmm5, %xmm4
        sqrtsd  %xmm4, %xmm4             # c = sound(q, ii, tiny)

        # SSE minsd has the required ternary-selection behavior here.
        minsd   %xmm3, %xmm1             # minp = minp < p ? minp : p
        minsd   %xmm4, %xmm2             # minc = minc < c ? minc : c

        addq    $56, %rax                # advance by one seven-double cell
        decl    %ecx
        jnz     .Lneighbour_loop

        # gradp = fabs(0.5 * (Q(i+1,PRES) - Q(i-1,PRES)))
        movsd   144(%r8), %xmm3
        subsd   32(%r8), %xmm3
        mulsd   %xmm6, %xmm3
        andpd   .LC_abs_mask(%rip), %xmm3

        # Compare gradp against 0.5 * minp.
        mulsd   %xmm6, %xmm1

        # divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
        movsd   120(%r8), %xmm4
        subsd   8(%r8), %xmm4
        mulsd   %xmm6, %xmm4

        # Form -(0.1 * minc).
        mulsd   %xmm7, %xmm2
        xorpd   .LC_sign_mask(%rip), %xmm2

        # Ordered >= comparisons: NaNs make the corresponding result false.
        ucomisd %xmm1, %xmm3
        setae   %al                      # gradp >= 0.5 * minp
        ucomisd %xmm4, %xmm2
        setae   %cl                      # -(0.1 * minc) >= divv

        andb    %cl, %al
        movzbl  %al, %eax
        movq    %rax, (%rdx)

        addq    $8, %rdx
        addq    $56, %r8
        decq    %rdi
        jnz     .Lcell_loop

.Lreturn:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
