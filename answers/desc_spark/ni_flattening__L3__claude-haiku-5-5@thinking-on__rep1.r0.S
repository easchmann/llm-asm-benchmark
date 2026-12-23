/* ni_flattening: per-cell flattening coefficient for the x86-64 SysV ABI.
 *   void ni_flattening(long n, const double *q, double *flat);
 *
 * q[7*(i+2)+v] is variable v (0=rho,1=vx,2=vy,3=vz,4=p,5=gamma,6=e) of cell i.
 * Cell i is addressed with pc = q + 56*(i+2) bytes; neighbours are at
 * pc +/- 56*k bytes, and the pressure of cell i+k sits at offset 56*k+32.
 *
 * Registers:
 *   rdi = n, rsi = q, rdx = flat
 *   rcx = i, rax = pc
 *   xmm15 = 0x7fffffffffffffff in each lane (abs mask)
 */

    .section .rodata
    .align 8
.LC_tiny:  .double 1e-99
.LC_085:   .double 0.85
.LC_010:   .double 0.10
.LC_075:   .double 0.75
.LC_050:   .double 0.50
.LC_one:   .double 1.0

    .section .note.GNU-stack,"",@progbits
    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    test    %rdi, %rdi
    jle     .Ldone

    /* abs mask in xmm15 */
    pcmpeqd %xmm15, %xmm15
    psrlq   $1, %xmm15

    xor     %ecx, %ecx
    lea     112(%rsi), %rax          /* pc for cell 0 = q + 56*2 */

.Lloop:
    /* d = |p(i+1) - p(i-1)| */
    movsd   88(%rax), %xmm0          /* p(i+1) */
    subsd   -24(%rax), %xmm0         /* - p(i-1) */
    andpd   %xmm15, %xmm0            /* xmm0 = d */

    /* e = |p(i+2) - p(i-2)| */
    movsd   144(%rax), %xmm1         /* p(i+2) */
    subsd   -80(%rax), %xmm1         /* - p(i-2) */
    andpd   %xmm15, %xmm1            /* xmm1 = e */

    /* b = d / max(e, 1e-99) */
    movsd   .LC_tiny(%rip), %xmm2
    maxsd   %xmm1, %xmm2             /* xmm2 = max(1e-99, e) */
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3             /* xmm3 = b */

    /* z = d / (gamma * p(i)) */
    movsd   40(%rax), %xmm4          /* gamma(i) */
    mulsd   32(%rax), %xmm4          /* * p(i) */
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5             /* xmm5 = z */

    /* if vx(i+1) < vx(i) then compute, else flat = 1 */
    movsd   64(%rax), %xmm6          /* vx(i+1) */
    ucomisd 8(%rax), %xmm6           /* compare xmm6 with vx(i) */
    jae     .Lone

    /* t1 = clamp((0.85 - b) / 0.10, 0, 1) */
    movsd   .LC_085(%rip), %xmm7
    subsd   %xmm3, %xmm7
    divsd   .LC_010(%rip), %xmm7
    xorpd   %xmm8, %xmm8             /* 0.0 */
    maxsd   %xmm8, %xmm7
    movsd   .LC_one(%rip), %xmm8     /* 1.0 */
    minsd   %xmm8, %xmm7             /* xmm7 = t1 */

    /* t2 = min((0.75 - z) / 0.50, 1) */
    movsd   .LC_075(%rip), %xmm9
    subsd   %xmm5, %xmm9
    divsd   .LC_050(%rip), %xmm9
    minsd   %xmm8, %xmm9             /* xmm9 = t2 */

    /* flat = min(max(t1, t2), 1) */
    maxsd   %xmm9, %xmm7
    minsd   %xmm8, %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)
    jmp     .Lnext

.Lone:
    movsd   .LC_one(%rip), %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)

.Lnext:
    add     $56, %rax                /* next cell */
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
