	.text
	.p2align	4
	.globl	ni_flattening
	.type	ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat
   value v of cell i is q[7*(i+2)+v]; cell i base byte offset = 56*i + 112.
   Offsets relative to the base of cell i (%r8):
     p[i-2] = -80, p[i-1] = -24, u[i] = +8, p[i] = +32, gamma[i] = +40,
     u[i+1] = +64, p[i+1] = +88, p[i+2] = +144                     */

ni_flattening:
	leaq	112(%rsi), %r8		/* base of cell 0 in q */
	leaq	(%rdx,%rdi,8), %r9	/* end of flat */

	movaps	.LC_abs(%rip), %xmm15	/* abs-value mask */
	movsd	.LC_one(%rip), %xmm14	/* 1.0    */
	movsd	.LC_1em99(%rip), %xmm13	/* 1e-99  */
	movsd	.LC_085(%rip), %xmm12	/* 0.85   */
	movsd	.LC_010(%rip), %xmm11	/* 0.10   */
	movsd	.LC_075(%rip), %xmm10	/* 0.75   */
	movsd	.LC_050(%rip), %xmm9	/* 0.50   */
	xorps	%xmm8, %xmm8		/* 0.0    */

	.p2align	4
.Lloop:
	/* d1 = |p[i+1] - p[i-1]| */
	movsd	88(%r8), %xmm0
	subsd	-24(%r8), %xmm0
	andpd	%xmm15, %xmm0		/* xmm0 = d1 */

	/* d2 = |p[i+2] - p[i-2]| */
	movsd	144(%r8), %xmm1
	subsd	-80(%r8), %xmm1
	andpd	%xmm15, %xmm1		/* xmm1 = d2 */
	maxsd	%xmm13, %xmm1		/* max(d2, 1e-99) */

	/* b = d1 / max(d2, 1e-99) */
	movaps	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* xmm2 = b */

	/* z = d1 / (gamma[i]*p[i]) */
	movsd	40(%r8), %xmm3		/* gamma[i] */
	mulsd	32(%r8), %xmm3		/* gamma[i]*p[i] */
	movaps	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		/* xmm4 = z */

	/* a = max(0, min(1, (0.85 - b)/0.10)) */
	movaps	%xmm12, %xmm5
	subsd	%xmm2, %xmm5		/* 0.85 - b */
	divsd	%xmm11, %xmm5		/* / 0.10 */
	minsd	%xmm14, %xmm5		/* min(1, .) */
	maxsd	%xmm8, %xmm5		/* max(0, .) -> xmm5 = a */

	/* if (u[i+1] < u[i]) f = max(a, min(1, (0.75 - z)/0.50)); else f = 1 */
	movsd	64(%r8), %xmm6		/* u[i+1] */
	ucomisd	8(%r8), %xmm6		/* compare u[i+1] vs u[i] */
	jae	1f			/* u[i+1] >= u[i] -> keep f = 1 */

	movaps	%xmm10, %xmm6
	subsd	%xmm4, %xmm6		/* 0.75 - z */
	divsd	%xmm9, %xmm6		/* / 0.50 */
	minsd	%xmm14, %xmm6		/* min(1, .) */
	maxsd	%xmm6, %xmm5		/* f = max(a, .) */
	jmp	2f
1:
	movaps	%xmm14, %xmm5		/* f = 1 */
2:
	minsd	%xmm14, %xmm5		/* flat[i] = min(1, f) */
	movsd	%xmm5, (%rdx)

	addq	$8, %rdx
	addq	$56, %r8		/* advance one cell (7 doubles) */
	cmpq	%r9, %rdx
	jb	.Lloop
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align	4
.LC_abs:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF
	.p2align	3
.LC_one:
	.double	1.0
.LC_1em99:
	.double	1e-99
.LC_085:
	.double	0.85
.LC_010:
	.double	0.1
.LC_075:
	.double	0.75
.LC_050:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
