/* spark_shockdetect: x86-64 SysV implementation (GNU as, AT&T syntax)
 *
 * Register use (all caller-saved, so no stack frame is needed):
 *   rdi  n                 rcx  loop counter i
 *   r9   q + 56*i          (base of cell i-1; cell i is +56, cell i+1 is +112)
 *   r8   &shock[i]
 *   xmm15 tiny
 *   xmm0 minp   xmm1 minc
 *   xmm2..xmm5  temporaries
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* SOUND o : xmm2 = sound(cell at base r9+o)
 *   r   = max(r, tiny)  (r > tiny ? r : tiny)
 *   c   = sqrt(gamma * p / r)
 * Field offsets within a cell: DENS 0, PRES 32, GAMC 40 (bytes).
 */
        .macro  SOUND o
        movsd   \o(%r9), %xmm2          /* r */
        maxsd   %xmm15, %xmm2           /* r > tiny ? r : tiny */
        movsd   \o+40(%r9), %xmm3       /* gamma */
        mulsd   \o+32(%r9), %xmm3       /* gamma * p */
        divsd   %xmm2, %xmm3            /* gamma * p / r' */
        sqrtsd  %xmm3, %xmm2            /* c */
        .endm

spark_shockdetect:
        movapd  %xmm0, %xmm15          /* tiny */
        movq    %rdx, %r8               /* shock pointer */
        movq    %rsi, %r9               /* q: cell -1 base for i = 0 */
        xorl    %ecx, %ecx              /* i = 0 */
        testq   %rdi, %rdi
        jle     2f

1:
        /* minp = minc = DBL_MAX */
        movsd   .LCmax(%rip), %xmm0
        movapd  %xmm0, %xmm1

        /* ii = i-1 : cell base r9 */
        minsd   32(%r9), %xmm0          /* minp = minp < p ? minp : p */
        SOUND   0
        minsd   %xmm2, %xmm1            /* minc = minc < c ? minc : c */

        /* ii = i : cell base r9+56 */
        minsd   88(%r9), %xmm0
        SOUND   56
        minsd   %xmm2, %xmm1

        /* ii = i+1 : cell base r9+112 */
        minsd   144(%r9), %xmm0
        SOUND   112
        minsd   %xmm2, %xmm1

        /* divv = 0.5 * (vx(i+1) - vx(i-1)) */
        movsd   120(%r9), %xmm2
        subsd   8(%r9), %xmm2
        mulsd   .LChalf(%rip), %xmm2

        /* gradp = |0.5 * (p(i+1) - p(i-1))| */
        movsd   144(%r9), %xmm3
        subsd   32(%r9), %xmm3
        mulsd   .LChalf(%rip), %xmm3
        andpd   .LCabs(%rip), %xmm3

        /* A = gradp >= 0.5 * minp  (false if unordered) */
        movapd  %xmm0, %xmm4
        mulsd   .LChalf(%rip), %xmm4
        ucomisd %xmm4, %xmm3            /* flags from gradp - 0.5*minp */
        setae   %al

        /* B = -(0.1 * minc) >= divv  (false if unordered) */
        movapd  %xmm1, %xmm5
        mulsd   .LCtenth(%rip), %xmm5
        xorpd   .LCsign(%rip), %xmm5    /* negate */
        ucomisd %xmm2, %xmm5            /* flags from -(0.1*minc) - divv */
        setae   %r10b

        andb    %r10b, %al
        movzbl  %al, %eax
        movq    %rax, (%r8)             /* shock[i] */

        addq    $56, %r9                /* next cell window */
        addq    $8, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      1b
2:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.LCabs:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LCsign:
        .quad   0x8000000000000000, 0x8000000000000000
.LCmax:
        .quad   0x7fefffffffffffff      /* DBL_MAX */
.LChalf:
        .double 0.5
.LCtenth:
        .double 0.1

        .section .note.GNU-stack,"",@progbits
