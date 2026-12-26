    .section .rodata
    .p2align 3
.LC_abs_mask:
    .quad   0x7fffffffffffffff
.LC_one:
    .quad   0x3ff0000000000000
.LC_p85:
    .quad   0x3feb333333333333
    /* IEEE value of the constant expression (0.85 - 0.75). */
.LC_f_scale:
    .quad   0x3fb9999999999998
.LC_p75:
    .quad   0x3fe8000000000000
.LC_half:
    .quad   0x3fe0000000000000
.LC_eps:
    .double 1.0e-99

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    /*
     * Arguments:
     *   %rdi = n
     *   %rsi = q
     *   %rdx = flat
     *
     * %r9 points to cell ii=i-1.  Since ii+3 = i+2, this starts at
     * byte offset 2*7*8 = 112.
     */
    movsd   .LC_abs_mask(%rip), %xmm15   /* absolute-value mask */
    movsd   .LC_one(%rip),      %xmm14   /* 1.0 */
    xorpd   %xmm13,             %xmm13   /* 0.0 */
    movsd   .LC_p85(%rip),      %xmm12   /* 0.85 */
    movsd   .LC_f_scale(%rip),  %xmm11
    movsd   .LC_p75(%rip),      %xmm10   /* 0.75 */
    movsd   .LC_half(%rip),     %xmm9    /* 0.5 */
    movsd   .LC_eps(%rip),      %xmm8    /* 1e-99 */

    leaq    112(%rsi), %r9
    xorl    %ecx, %ecx                   /* i = 0 */

    .p2align 4
.Lrow_loop:
    movapd  %xmm14, %xmm7                /* m = 1.0 */
    movq    %r9, %r10                    /* current cell ii */
    movl    $3, %eax                     /* ii = i-1, i, i+1 */

    .p2align 4
.Lcell_loop:
    /*
     * Cell-field byte offsets:
     *   VELX=8, PRES=32, GAMC=40; one cell is 56 bytes.
     */

    /* xmm0 = ad = |q[ii+1,PRES] - q[ii-1,PRES]| */
    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   %xmm15, %xmm0

    /*
     * xmm1 = max(|q[ii+2,PRES] - q[ii-2,PRES]|, 1e-99),
     * with the same ordered-comparison behavior as the C expression.
     */
    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm8, %xmm1

    /* xmm3 = beta = ad / denominator */
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3

    /* xmm0 = z = ad / (q[ii,GAMC] * q[ii,PRES]) */
    movsd   40(%r10), %xmm2
    mulsd   32(%r10), %xmm2
    divsd   %xmm2, %xmm0

    /*
     * xmm4 = f = clamp((0.85-beta)/(0.85-0.75), 0, 1).
     * MINSD/MAXSD's second-source result on unordered/equal operands
     * reproduces the C ternary expressions.
     */
    movapd  %xmm12, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm14, %xmm4
    maxsd   %xmm13, %xmm4

    /* Test q[ii+1,VELX] < q[ii-1,VELX]. */
    movsd   -48(%r10), %xmm5             /* x-velocity at ii-1 */
    ucomisd 64(%r10), %xmm5              /* compare with ii+1 */
    ja      .Lcompressing

    movapd  %xmm14, %xmm4                /* f = 1.0 */
    jmp     .Lfactor_done

    .p2align 4
.Lcompressing:
    /* xmm5 = fz = min((0.75-z)/(0.75-0.25), 1) */
    movapd  %xmm10, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm9, %xmm5
    minsd   %xmm14, %xmm5

    /* f = f > fz ? f : fz */
    maxsd   %xmm5, %xmm4

.Lfactor_done:
    /* m = m < f ? m : f */
    minsd   %xmm4, %xmm7

    addq    $56, %r10
    decl    %eax
    jne     .Lcell_loop

    movsd   %xmm7, (%rdx)                /* flat[i] = m */
    addq    $8, %rdx
    addq    $56, %r9
    incq    %rcx
    cmpq    %rdi, %rcx
    jne     .Lrow_loop

    ret
    .size   spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
