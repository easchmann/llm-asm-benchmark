	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2.
 *   Q(i,v) = q[7*(i+3)+v]  ->  byte offset 56*(i+3) + 8*v
 * We keep rsi = q + 168 so that Q(i,v) lives at rsi + 56*i + 8*v.
 * Field byte offsets within a cell: DENS 0, VELX 8, VELY 16, VELZ 24,
 *                                   PRES 32, GAMC 40, RHOE 48.
 */

spark_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	addq	$168, %rsi		/* base pointer for cell 0 */
	xorl	%eax, %eax		/* i = 0 */

	vmovsd	.Lc085(%rip),  %xmm8	/* 0.85  */
	vmovsd	.Lc010(%rip),  %xmm9	/* 0.10  = 0.85 - 0.75 */
	vmovsd	.Lc075(%rip),  %xmm10	/* 0.75  */
	vmovsd	.Lc050(%rip),  %xmm11	/* 0.50  = 0.75 - 0.25 */
	vmovsd	.Lctiny(%rip), %xmm12	/* 1e-99 */
	vmovsd	.Lcone(%rip),  %xmm13	/* 1.0   */
	vxorpd	%xmm14, %xmm14, %xmm14	/* 0.0   */
	vmovsd	.Lcabs(%rip),  %xmm15	/* absolute-value mask */

	.p2align 4
.Louter:
	leaq	(%rax,%rax,6), %rcx	/* 7*i  */
	shlq	$3, %rcx		/* 56*i */
	addq	%rsi, %rcx		/* &Q(i,DENS) */

	vmovapd	%xmm13, %xmm7		/* m = 1.0  */
	movq	$-56, %r9		/* ii = i-1 */

	.p2align 4
.Linner:
	leaq	(%rcx,%r9), %r8		/* &Q(ii,DENS) */

	/* ad = |Q(ii+1,PRES) - Q(ii-1,PRES)| */
	vmovsd	88(%r8), %xmm0
	vsubsd	-24(%r8), %xmm0, %xmm0
	vandpd	%xmm15, %xmm0, %xmm0

	/* ad2 = max(|Q(ii+2,PRES) - Q(ii-2,PRES)|, 1e-99) */
	vmovsd	144(%r8), %xmm1
	vsubsd	-80(%r8), %xmm1, %xmm1
	vandpd	%xmm15, %xmm1, %xmm1
	vmaxsd	%xmm12, %xmm1, %xmm1

	vdivsd	%xmm1, %xmm0, %xmm2	/* beta = ad / ad2 */

	/* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
	vmovsd	40(%r8), %xmm3
	vmulsd	32(%r8), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm3

	/* f = (0.85 - beta)/0.10, clamped to [0,1] */
	vsubsd	%xmm2, %xmm8, %xmm4
	vdivsd	%xmm9, %xmm4, %xmm4
	vminsd	%xmm13, %xmm4, %xmm4
	vmaxsd	%xmm14, %xmm4, %xmm4

	/* mask = Q(ii+1,VELX) < Q(ii-1,VELX) */
	vmovsd	64(%r8), %xmm5
	vcmpltsd -48(%r8), %xmm5, %xmm5

	/* fz = min((0.75 - z)/0.50, 1.0) ; f' = max(f, fz) */
	vsubsd	%xmm3, %xmm10, %xmm3
	vdivsd	%xmm11, %xmm3, %xmm3
	vminsd	%xmm13, %xmm3, %xmm3
	vmaxsd	%xmm3, %xmm4, %xmm3

	/* f = mask ? max(f,fz) : 1.0 */
	vblendvpd %xmm5, %xmm3, %xmm13, %xmm4

	vminsd	%xmm4, %xmm7, %xmm7	/* m = (m < f) ? m : f */

	addq	$56, %r9
	cmpq	$112, %r9
	jne	.Linner

	vmovsd	%xmm7, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jne	.Louter

.Ldone:
	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.align 8
.Lc085:		.double 0.85
.Lc010:		.double 0.1
.Lc075:		.double 0.75
.Lc050:		.double 0.5
.Lctiny:	.double 1e-99
.Lcone:		.double 1.0
.Lcabs:		.quad 0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
