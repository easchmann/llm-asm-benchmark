	.text

	.macro	SOUND base, off, pres, snd, t0
	vmovsd	\off+32(\base), \pres		/* pressure */
	vmovsd	\off+0(\base), \t0		/* density  */
	vmaxsd	%xmm0, \t0, \t0			/* max(rho, tiny) */
	vmulsd	\off+40(\base), \pres, \snd	/* gamc * pres */
	vdivsd	\t0, \snd, \snd
	vsqrtsd	\snd, \snd, \snd
	.endm

	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 */
spark_shockdetect:
	.cfi_startproc
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rsi, %r8			/* r8 = &cell(i-1) for i = 0 */

	vmovsd	.Lhalf(%rip), %xmm7		/* 0.5 */
	vmovsd	.Lptone(%rip), %xmm8		/* 0.1 */
	vmovsd	.Labsmask(%rip), %xmm14		/* 0x7fff... */
	vmovsd	.Lsgnmask(%rip), %xmm15		/* 0x8000... */

	/* prime the sliding window with cells -1 and 0 */
	SOUND	%r8, 0,   %xmm1, %xmm2, %xmm9	/* p0,c0 : cell i-1 */
	SOUND	%r8, 56,  %xmm3, %xmm4, %xmm9	/* p1,c1 : cell i   */

	.p2align 4
.Lloop:
	SOUND	%r8, 112, %xmm5, %xmm6, %xmm9	/* p2,c2 : cell i+1 */

	/* minp = min(p0, p1, p2) */
	vminsd	%xmm1, %xmm3, %xmm10
	vminsd	%xmm10, %xmm5, %xmm10
	/* minc = min(c0, c1, c2) */
	vminsd	%xmm2, %xmm4, %xmm11
	vminsd	%xmm11, %xmm6, %xmm11

	/* divv = 0.5 * (velx(i+1) - velx(i-1)) */
	vmovsd	120(%r8), %xmm12
	vsubsd	8(%r8), %xmm12, %xmm12
	vmulsd	%xmm7, %xmm12, %xmm12

	/* gradp = |0.5 * (pres(i+1) - pres(i-1))| */
	vsubsd	%xmm1, %xmm5, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vandpd	%xmm14, %xmm13, %xmm13

	/* gradp >= 0.5 * minp */
	vmulsd	%xmm7, %xmm10, %xmm10
	vcomisd	%xmm10, %xmm13
	setae	%al

	/* -(0.1 * minc) >= divv */
	vmulsd	%xmm8, %xmm11, %xmm11
	vxorpd	%xmm15, %xmm11, %xmm11
	vcomisd	%xmm12, %xmm11
	setae	%cl

	andl	%ecx, %eax
	movzbl	%al, %eax
	movq	%rax, (%rdx)

	/* shift window: (p0,c0) <- (p1,c1), (p1,c1) <- (p2,c2) */
	vmovapd	%xmm3, %xmm1
	vmovapd	%xmm4, %xmm2
	vmovapd	%xmm5, %xmm3
	vmovapd	%xmm6, %xmm4

	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop

.Lret:
	ret
	.cfi_endproc
	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.p2align 4
.Lhalf:
	.quad	0x3fe0000000000000		/* 0.5 */
.Lptone:
	.quad	0x3fb999999999999a		/* 0.1 */
.Labsmask:
	.quad	0x7fffffffffffffff
.Lsgnmask:
	.quad	0x8000000000000000

	.section .note.GNU-stack,"",@progbits
