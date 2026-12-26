/* x86-64 GNU assembler (AT&T syntax), SysV ABI, Linux
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell k (k = -3 .. n+2) occupies 7 consecutive doubles starting
 * at q[7*(k+3)]: [0]=density [1]=xvel [2]=yvel [3]=zvel [4]=pressure
 * [5]=gamma [6]=internal energy.
 *
 * Address of component v of cell k = q + 8*(7*(k+3)+v)
 *                                   = (q+168) + 56*k + 8*v
 * Let base = q+168.  p(k) = base+56k+32, u(k) = base+56k+8,
 * gamma(k) = base+56k+40.
 */

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
tiny:
    .double 1e-99
c085:
    .double 0.85
c075:
    .double 0.75
c025:
    .double 0.25
c_one:
    .double 1.0
c_zero:
    .double 0.0

    .section .text
    .globl spark_flattening
    .type spark_flattening,@function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    lea 168(%rsi), %rsi          /* rsi = base = q+168 */

    /* precompute the two constant denominators as they would be
       computed in double precision by the literal formulas */
    movsd c085(%rip), %xmm8
    subsd c075(%rip), %xmm8      /* xmm8 = 0.85 - 0.75 */
    movsd c075(%rip), %xmm9
    subsd c025(%rip), %xmm9      /* xmm9 = 0.75 - 0.25 */

    xor %eax, %eax               /* i = 0 */
.Louter:
    cmp %rdi, %rax
    jge .Ldone

    movsd c_one(%rip), %xmm0     /* m = 1.0 */
    lea -1(%rax), %r11           /* j = i-1 */
    mov $3, %r9d                 /* 3 inner iterations: j = i-1, i, i+1 */
.Linner:
    mov %r11, %r10
    imul $56, %r10
    add %rsi, %r10               /* r10 = jbase = base + 56*j */

    /* d1 = |p(j+1) - p(j-1)| */
    movsd 88(%r10), %xmm1
    movsd -24(%r10), %xmm2
    subsd %xmm2, %xmm1
    andpd absmask(%rip), %xmm1

    /* d2 = |p(j+2) - p(j-2)|, then max(d2, tiny) */
    movsd 144(%r10), %xmm2
    movsd -80(%r10), %xmm3
    subsd %xmm3, %xmm2
    andpd absmask(%rip), %xmm2
    maxsd tiny(%rip), %xmm2

    /* beta = d1 / d2 */
    movsd %xmm1, %xmm3
    divsd %xmm2, %xmm3

    /* z = d1 / (gamma(j)*p(j)) */
    movsd 40(%r10), %xmm4
    movsd 32(%r10), %xmm5
    mulsd %xmm5, %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm4, %xmm5

    /* f = max(0, min(1, (0.85-beta)/(0.85-0.75))) */
    movsd c085(%rip), %xmm4
    subsd %xmm3, %xmm4
    divsd %xmm8, %xmm4
    minsd c_one(%rip), %xmm4
    maxsd c_zero(%rip), %xmm4

    /* if u(j+1) < u(j-1): f = max(f, min(1, (0.75-z)/(0.75-0.25)))
       else: f = 1 */
    movsd 64(%r10), %xmm6
    movsd -48(%r10), %xmm7
    ucomisd %xmm7, %xmm6
    jb .Ltrue
    movsd c_one(%rip), %xmm4
    jmp .Lend_f
.Ltrue:
    movsd c075(%rip), %xmm6
    subsd %xmm5, %xmm6
    divsd %xmm9, %xmm6
    minsd c_one(%rip), %xmm6
    maxsd %xmm4, %xmm6
    movsd %xmm6, %xmm4
.Lend_f:
    minsd %xmm4, %xmm0           /* m = min(m, f) */

    inc %r11
    dec %r9d
    jnz .Linner

    movsd %xmm0, (%rdx,%rax,8)
    inc %rax
    jmp .Louter
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening
