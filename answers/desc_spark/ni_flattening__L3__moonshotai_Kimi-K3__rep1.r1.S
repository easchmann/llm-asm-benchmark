	.file	"ni_flattening.S"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
/*
 * void ni_flattening(long n /* rdi *\/, const double *q /* rsi *\/,
 *                    double *flat /* rdx *\/)
 *
 * Field offsets (bytes) for cell i, advancing rsi by 56 per iteration:
 *   vx[i]   = q[7*(i+2)+1]  -> 120 + 56*i
 *   P[i]    = q[7*(i+2)+4]  -> 144 + 56*i
 *   gamma[i]= q[7*(i+2)+5]  -> 152 + 56*i
 *   P[i-1]  = q[7*(i+1)+4]  ->  88 + 56*i
 *   P[i+1]  = q[7*(i+3)+4]  -> 200 + 56*i
 *   P[i-2]  = q[7*i+4]      ->  32 + 56*i
 *   P[i+2]  = q[7*(i+4)+4]  -> 256 + 56*i
 *   vx[i+1] = q[7*(i+3)+1]  -> 176 + 56*i
 */
ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone
.Lloop:
	/* d = |P[i+1] - P[i-1]| */
	movsd	200(%rsi), %xmm0
	subsd	88(%rsi), %xmm0
	andpd	.Labs_mask(%rip), %xmm0	/* xmm0 = d */

	/* denom = max(|P[i+2] - P[i-2]|, 1e-99) */
	movsd	256(%rsi), %xmm1
	subsd	32(%rsi), %xmm1
	andpd	.Labs_mask(%rip), %xmm1
	maxsd	.Lc_eps(%rip), %xmm1	/* xmm1 = denom */

	/* b = d / denom */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* xmm2 = b */

	/* z = d / (gamma[i] * P[i]) */
	movsd	152(%rsi), %xmm3	/* gamma[i] */
	mulsd	144(%rsi), %xmm3	/* gamma[i]*P[i] */
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		/* xmm4 = z */

	/* h1 = clamp((0.85 - b)/0.10, 0, 1) */
	movsd	.Lc0p85(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.Lc0p10(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5		/* >= 0 */
	minsd	.Lc1(%rip), %xmm5	/* <= 1, xmm5 = h1 */

	/* h2 = min((0.75 - z)/0.50, 1) */
	movsd	.Lc0p75(%rip), %xmm7
	subsd	%xmm4, %xmm7
	divsd	.Lc0p50(%rip), %xmm7
	minsd	.Lc1(%rip), %xmm7	/* xmm7 = h2 */

	/* r = min(max(h1, h2), 1) */
	maxsd	%xmm7, %xmm5
	minsd	.Lc1(%rip), %xmm5	/* xmm5 = r */

	/* if vx[i+1] < vx[i] use r, else 1 */
	movsd	176(%rsi), %xmm0	/* vx[i+1] */
	ucomisd	120(%rsi), %xmm0	/* vx[i+1] vs vx[i] */
	jb	.Luse_r
	movsd	.Lc1(%rip), %xmm5
.Luse_r:
	movsd	%xmm5, (%rdx)
	addq	$56, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lloop
.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata.cst16,"aM",@progbits,16
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.rodata.cst8,"aM",@progbits,8
	.p2align	3
.Lc_eps:
	.double	1e-99
.Lc0p85:
	.double	0.85
.Lc0p10:
	.double	0.10
.Lc0p75:
	.double	0.75
.Lc0p50:
	.double	0.50
.Lc1:
	.double	1.0

	.section	.note.GNU-stack,"",@progbits
