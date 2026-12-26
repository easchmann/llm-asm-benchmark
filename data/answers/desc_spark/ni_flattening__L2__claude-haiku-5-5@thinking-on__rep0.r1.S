/* ni_flattening: NI flattening coefficient for n cells (x86-64 SysV, GNU as, AT&T syntax)

   void ni_flattening(long n, const double *q, double *flat)
     rdi = n, rsi = q, rdx = flat

   Cell i occupies q[7*(i+2) .. 7*(i+2)+6] (56 bytes per cell).
   Field offsets within a cell: density 0, u 8, v 16, w 24, p 32, gamma 40, e 48.
   r8 points at cell i, so cell i+k is at r8 + 56*k.
*/

        .section .rodata
        .balign 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .balign 8
.LC085: .double 0.85
.LC075: .double 0.75
.LC025: .double 0.25
.LC1:   .double 1.0
.LCETA: .double 1e-99

        .text
        .globl ni_flattening
        .type  ni_flattening, @function
ni_flattening:
        test    %rdi, %rdi
        jle     .Lret

        /* Hoisted constants */
        movsd   .LC085(%rip), %xmm8        /* 0.85 */
        movsd   .LC075(%rip), %xmm10       /* 0.75 */
        movapd  %xmm8, %xmm9
        subsd   %xmm10, %xmm9              /* xmm9 = 0.85 - 0.75 */
        movapd  %xmm10, %xmm11
        subsd   .LC025(%rip), %xmm11       /* xmm11 = 0.75 - 0.25 */
        movsd   .LC1(%rip), %xmm12         /* 1.0 */
        xorpd   %xmm13, %xmm13             /* 0.0 */
        movsd   .LCETA(%rip), %xmm14       /* eta = 1e-99 */

        xor     %ecx, %ecx                 /* i = 0 */
        lea     112(%rsi), %r8             /* &cell 0 = q + 7*2 doubles */

.Lloop:
        /* dp = |p_{i+1} - p_{i-1}| */
        movsd   88(%r8), %xmm0             /* p_{i+1} */
        subsd   -24(%r8), %xmm0            /* - p_{i-1} */
        andpd   .Labsmask(%rip), %xmm0
        movapd  %xmm0, %xmm3               /* keep dp in xmm3 */

        /* D2 = max(eta, |p_{i+2} - p_{i-2}|) */
        movsd   144(%r8), %xmm1            /* p_{i+2} */
        subsd   -80(%r8), %xmm1            /* - p_{i-2} */
        andpd   .Labsmask(%rip), %xmm1
        maxsd   %xmm14, %xmm1

        /* b = dp / D2 */
        divsd   %xmm1, %xmm0               /* xmm0 = b */

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
        movapd  %xmm8, %xmm1
        subsd   %xmm0, %xmm1               /* 0.85 - b */
        divsd   %xmm9, %xmm1
        minsd   %xmm12, %xmm1
        maxsd   %xmm13, %xmm1              /* xmm1 = a */

        /* Only cells with u_i > u_{i+1} use the Z term; otherwise f = 1 */
        movsd   8(%r8), %xmm4              /* u_i */
        ucomisd 64(%r8), %xmm4             /* compare u_i with u_{i+1} */
        jbe     .Lstore_one                /* not (u_i > u_{i+1}), includes NaN */

        /* Z = dp / (gamma_i * p_i) */
        movsd   40(%r8), %xmm4             /* gamma_i */
        mulsd   32(%r8), %xmm4             /* gamma_i * p_i */
        movapd  %xmm3, %xmm5
        divsd   %xmm4, %xmm5               /* xmm5 = Z */

        /* g = min(1, (0.75 - Z) / 0.5) */
        movapd  %xmm10, %xmm6
        subsd   %xmm5, %xmm6               /* 0.75 - Z */
        divsd   %xmm11, %xmm6
        minsd   %xmm12, %xmm6

        /* f = max(a, g) */
        maxsd   %xmm6, %xmm1
        movsd   %xmm1, (%rdx,%rcx,8)
        jmp     .Lnext

.Lstore_one:
        movsd   %xmm12, (%rdx,%rcx,8)

.Lnext:
        add     $56, %r8
        inc     %rcx
        cmp     %rdi, %rcx
        jb      .Lloop

.Lret:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .note.GNU-stack, "", @progbits
