/* ni_flattening: x86-64 SysV, GNU as (AT&T syntax), SSE2 scalar code.
 *
 * Register use:
 *   rdi = n, rsi = q, rdx = flat
 *   rcx = i
 *   rax = address of cell i's record, q + 56*(i+2); advanced by 56 per iteration
 *   xmm7 = 0x7FFFFFFFFFFFFFFF in each lane (sign-clear mask for fabs)
 *
 * Min/max mapping (exact match of the C ternaries, including NaN behavior):
 *   minsd src,dst  -> dst = (dst < src) ? dst : src   i.e.  x < c ? x : c
 *   maxsd src,dst  -> dst = (dst > src) ? dst : src   i.e.  x > c ? x : c
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        pcmpeqd %xmm7, %xmm7
        psrlq   $1, %xmm7                /* sign-clear mask */

        leaq    112(%rsi), %rax          /* cell 0 = q + 7*2*8 = q + 112 */
        xorl    %ecx, %ecx               /* i = 0 */

.Lloop:
        cmpq    %rdi, %rcx
        jge     .Ldone

        /* dp = |P(i+1) - P(i-1)| ; PRES offset = 32 bytes within a cell */
        movsd   88(%rax), %xmm0          /* P(i+1) */
        subsd   -24(%rax), %xmm0         /* - P(i-1) */
        andpd   %xmm7, %xmm0             /* dp */

        /* dp2 = |P(i+2) - P(i-2)| */
        movsd   144(%rax), %xmm1         /* P(i+2) */
        subsd   -80(%rax), %xmm1         /* - P(i-2) */
        andpd   %xmm7, %xmm1             /* dp2 */

        /* dp2c = dp2 > 1e-99 ? dp2 : 1e-99 */
        maxsd   .LC_1e99(%rip), %xmm1

        /* b = dp / dp2c */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2             /* xmm2 = b */

        /* z = dp / (GAMC * PRES) ; GAMC offset 40, PRES offset 32 */
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4             /* xmm4 = z */

        /* a = (0.85 - b) / 0.10 ; a = a<1 ? a : 1 ; a = a>0 ? a : 0 */
        movsd   .LC_085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .LC_010(%rip), %xmm5
        minsd   .LC_1(%rip), %xmm5
        maxsd   .LC_0(%rip), %xmm5       /* xmm5 = a */

        /* f = 1.0 by default */
        movsd   .LC_1(%rip), %xmm6

        /* if (VELX(i+1) < VELX(i)) i.e. VELX(i) > VELX(i+1); VELX offset 8 */
        movsd   8(%rax), %xmm8           /* VELX(i) */
        ucomisd 64(%rax), %xmm8          /* compare VELX(i) with VELX(i+1) */
        jbe     .Lstore                  /* not (VELX(i) > VELX(i+1)) or unordered: f = 1 */

        /* fz = (0.75 - z) / 0.50 ; fz = fz<1 ? fz : 1 */
        movsd   .LC_075(%rip), %xmm9
        subsd   %xmm4, %xmm9
        divsd   .LC_050(%rip), %xmm9
        minsd   .LC_1(%rip), %xmm9       /* xmm9 = fz */

        /* f = a > fz ? a : fz */
        maxsd   %xmm9, %xmm5
        movapd  %xmm5, %xmm6             /* f */

.Lstore:
        /* flat[i] = f < 1 ? f : 1 */
        minsd   .LC_1(%rip), %xmm6
        movsd   %xmm6, (%rdx,%rcx,8)

        addq    $56, %rax
        incq    %rcx
        jmp     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 3
.LC_0:      .double 0.0
.LC_1:      .double 1.0
.LC_1e99:   .double 1e-99
.LC_085:    .double 0.85
.LC_010:    .double 0.10
.LC_075:    .double 0.75
.LC_050:    .double 0.50

        .section .note.GNU-stack,"",@progbits
