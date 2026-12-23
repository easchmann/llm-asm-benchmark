/* spark_weno: WENO-style reconstruction for n cells, 7 variables each.
 * SysV x86-64 ABI, GNU as, AT&T syntax. Scalar SSE2 only.
 *
 * Arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *            rcx=qm, r8=qp
 */

	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp
	/* stack: 0=f, 8=1-f, 16=smalldens, 24=smallpres */
	movsd	%xmm0, 16(%rsp)
	movsd	%xmm1, 24(%rsp)

	movq	%rdi, %r15		/* cells remaining */
	movq	%rsi, %r13		/* q + 56*i  (points at cell i-2) */
	movq	%rdx, %r14		/* flat + 8*i */
	movq	%rcx, %rbp		/* qm + 56*i */
	movq	%r8,  %rbx		/* qp + 56*i */

.Lcell:
	movsd	(%r14), %xmm0
	movsd	%xmm0, (%rsp)		/* f */
	movsd	ONE(%rip), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rsp)		/* 1-f */

	xorl	%eax, %eax		/* rax = 8*v */

.Lvar:
	/* s0..s4 in xmm0..xmm4 */
	movsd	(%r13,%rax), %xmm0
	movsd	56(%r13,%rax), %xmm1
	movsd	112(%r13,%rax), %xmm2
	movsd	168(%r13,%rax), %xmm3
	movsd	224(%r13,%rax), %xmm4

	/* b1 -> xmm6 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5		/* 2*s1 */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6		/* d1 = s0-2s1+s2 */
	movapd	%xmm1, %xmm7
	mulsd	C4(%rip), %xmm7		/* 4*s1 */
	movapd	%xmm2, %xmm8
	mulsd	C3(%rip), %xmm8		/* 3*s2 */
	movapd	%xmm0, %xmm9
	subsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9		/* e1 = s0-4s1+3s2 */
	mulsd	%xmm6, %xmm6
	mulsd	C1312(%rip), %xmm6
	mulsd	%xmm9, %xmm9
	mulsd	C14(%rip), %xmm9
	addsd	%xmm9, %xmm6		/* b1 */

	/* b2 -> xmm7 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5		/* 2*s2 */
	movapd	%xmm1, %xmm7
	subsd	%xmm5, %xmm7
	addsd	%xmm3, %xmm7		/* d2 = s1-2s2+s3 */
	movapd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8		/* e2 = s1-s3 */
	mulsd	%xmm7, %xmm7
	mulsd	C1312(%rip), %xmm7
	mulsd	%xmm8, %xmm8
	mulsd	C14(%rip), %xmm8
	addsd	%xmm8, %xmm7		/* b2 */

	/* b3 -> xmm8 */
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5		/* 2*s3 */
	movapd	%xmm2, %xmm8
	subsd	%xmm5, %xmm8
	addsd	%xmm4, %xmm8		/* d3 = s2-2s3+s4 */
	movapd	%xmm2, %xmm9
	mulsd	C3(%rip), %xmm9		/* 3*s2 */
	movapd	%xmm3, %xmm5
	mulsd	C4(%rip), %xmm5		/* 4*s3 */
	subsd	%xmm5, %xmm9
	addsd	%xmm4, %xmm9		/* e3 = 3s2-4s3+s4 */
	mulsd	%xmm8, %xmm8
	mulsd	C1312(%rip), %xmm8
	mulsd	%xmm9, %xmm9
	mulsd	C14(%rip), %xmm9
	addsd	%xmm9, %xmm8		/* b3 */

	/* tau = |b1 - b3| -> xmm10 */
	movapd	%xmm6, %xmm5
	subsd	%xmm8, %xmm5
	andpd	ABSMASK(%rip), %xmm5
	movapd	%xmm5, %xmm10

	/* c1 -> xmm12 */
	movapd	%xmm6, %xmm11
	addsd	EPS(%rip), %xmm11
	movapd	%xmm10, %xmm12
	divsd	%xmm11, %xmm12
	addsd	ONE(%rip), %xmm12
	/* c2 -> xmm13 */
	movapd	%xmm7, %xmm11
	addsd	EPS(%rip), %xmm11
	movapd	%xmm10, %xmm13
	divsd	%xmm11, %xmm13
	addsd	ONE(%rip), %xmm13
	/* c3 -> xmm14 */
	movapd	%xmm8, %xmm11
	addsd	EPS(%rip), %xmm11
	movapd	%xmm10, %xmm14
	divsd	%xmm11, %xmm14
	addsd	ONE(%rip), %xmm14

	/* ---- right face weights: d = (0.1, 0.6, 0.3) -> xmm5,6,7 ---- */
	movapd	%xmm12, %xmm5
	mulsd	DR1(%rip), %xmm5
	movapd	%xmm13, %xmm6
	mulsd	DR2(%rip), %xmm6
	movapd	%xmm14, %xmm7
	mulsd	DR3(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7

	/* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
	movapd	%xmm0, %xmm9
	addsd	%xmm0, %xmm9		/* 2s0 */
	movapd	%xmm1, %xmm10
	mulsd	C7(%rip), %xmm10
	subsd	%xmm10, %xmm9		/* 2s0-7s1 */
	movapd	%xmm2, %xmm10
	mulsd	C11(%rip), %xmm10
	addsd	%xmm10, %xmm9		/* p1 */
	mulsd	%xmm5, %xmm9
	divsd	C6(%rip), %xmm9

	movapd	%xmm2, %xmm10
	mulsd	C5(%rip), %xmm10	/* 5s2 */
	subsd	%xmm1, %xmm10		/* 5s2-s1 */
	movapd	%xmm3, %xmm11
	addsd	%xmm3, %xmm11		/* 2s3 */
	addsd	%xmm11, %xmm10		/* p2 */
	mulsd	%xmm6, %xmm10
	divsd	C6(%rip), %xmm10
	addsd	%xmm10, %xmm9

	movapd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10		/* 2s2 */
	movapd	%xmm3, %xmm11
	mulsd	C5(%rip), %xmm11	/* 5s3 */
	addsd	%xmm11, %xmm10
	subsd	%xmm4, %xmm10		/* p3 */
	mulsd	%xmm7, %xmm10
	divsd	C6(%rip), %xmm10
	addsd	%xmm10, %xmm9		/* r raw */
	movapd	%xmm9, %xmm15

	/* ---- left face weights: d = (0.3, 0.6, 0.1) -> xmm5,6,7 ---- */
	movapd	%xmm12, %xmm5
	mulsd	DL1(%rip), %xmm5
	movapd	%xmm13, %xmm6
	mulsd	DL2(%rip), %xmm6
	movapd	%xmm14, %xmm7
	mulsd	DL3(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7

	/* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
	movapd	%xmm1, %xmm9
	mulsd	C5(%rip), %xmm9
	subsd	%xmm0, %xmm9		/* 5s1-s0 */
	movapd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10		/* 2s2 */
	addsd	%xmm10, %xmm9		/* l1 poly */
	mulsd	%xmm5, %xmm9
	divsd	C6(%rip), %xmm9

	movapd	%xmm1, %xmm10
	addsd	%xmm1, %xmm10		/* 2s1 */
	movapd	%xmm2, %xmm11
	mulsd	C5(%rip), %xmm11	/* 5s2 */
	addsd	%xmm11, %xmm10
	subsd	%xmm3, %xmm10		/* l2 poly */
	mulsd	%xmm6, %xmm10
	divsd	C6(%rip), %xmm10
	addsd	%xmm10, %xmm9

	movapd	%xmm2, %xmm10
	mulsd	C11(%rip), %xmm10	/* 11s2 */
	movapd	%xmm3, %xmm11
	mulsd	C7(%rip), %xmm11	/* 7s3 */
	subsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	addsd	%xmm4, %xmm11		/* 2s4 */
	addsd	%xmm11, %xmm10		/* l3 poly */
	mulsd	%xmm7, %xmm10
	divsd	C6(%rip), %xmm10
	addsd	%xmm10, %xmm9		/* l raw */

	/* blend with flat: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2 */
	mulsd	(%rsp), %xmm15
	movapd	%xmm2, %xmm10
	mulsd	8(%rsp), %xmm10
	addsd	%xmm10, %xmm15		/* r */

	mulsd	(%rsp), %xmm9
	movapd	%xmm2, %xmm10
	mulsd	8(%rsp), %xmm10
	addsd	%xmm10, %xmm9		/* l */

	/* if (r - s2)*(s2 - l) <= 0 then r = l = s2 */
	movapd	%xmm15, %xmm10
	subsd	%xmm2, %xmm10		/* r - s2 */
	movapd	%xmm2, %xmm11
	subsd	%xmm9, %xmm11		/* s2 - l */
	mulsd	%xmm11, %xmm10
	xorpd	%xmm12, %xmm12
	comisd	%xmm10, %xmm12		/* CF=1 if 0<prod or unordered: keep */
	jb	.Lkeep
	movapd	%xmm2, %xmm15
	movapd	%xmm2, %xmm9
.Lkeep:

	/* density (v=0) and pressure (v=4) floors */
	cmpq	$0, %rax
	jne	.Lnd
	maxsd	16(%rsp), %xmm15
	maxsd	16(%rsp), %xmm9
.Lnd:
	cmpq	$32, %rax
	jne	.Lnp
	maxsd	24(%rsp), %xmm15
	maxsd	24(%rsp), %xmm9
.Lnp:
	movsd	%xmm15, (%rbx,%rax)	/* qp */
	movsd	%xmm9,  (%rbp,%rax)	/* qm */

	addq	$8, %rax
	cmpq	$56, %rax
	jne	.Lvar

	addq	$8,  %r14
	addq	$56, %r13
	addq	$56, %rbp
	addq	$56, %rbx
	decq	%r15
	jnz	.Lcell

	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
.Lret:
	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align	4
ABSMASK:	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
ONE:		.double	1.0
EPS:		.double	1e-36
C1312:		.double	1.0833333333333333	/* 13/12 */
C14:		.double	0.25
C3:		.double	3.0
C4:		.double	4.0
C5:		.double	5.0
C6:		.double	6.0
C7:		.double	7.0
C11:		.double	11.0
DR1:		.double	0.1
DR2:		.double	0.6
DR3:		.double	0.3
DL1:		.double	0.3
DL2:		.double	0.6
DL3:		.double	0.1

	.section	.note.GNU-stack,"",@progbits
