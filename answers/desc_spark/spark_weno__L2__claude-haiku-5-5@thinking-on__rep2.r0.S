/*
 * spark_weno: WENO-Z reconstruction (scalar SSE2, x86-64 SysV, GNU as AT&T)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Register use:
 *   rdi = loop counter, rsi = q, rdx = flat, r8 = qp, r9 = qm (from rcx)
 *   rax = 8*i (flat byte offset), r11 = 56*i (cell byte offset)
 *   xmm14 = f/6, xmm15 = 1-f (per cell)
 *   xmm2..xmm6 = stencil a..e (a = q_{i-2}, ..., e = q_{i+2})
 *   xmm7..xmm13, xmm0, xmm1 = temporaries
 * smalldens and smallpres are kept in the red zone (leaf function, no calls).
 */

	.section .rodata
	.align 8
.Lk13_12:	.double 1.0833333333333333	/* 13/12 */
.Lk025:		.double 0.25
.Lkeps:		.double 1e-36
.Lk1:		.double 1.0
.Lk3:		.double 3.0
.Lk5:		.double 5.0
.Lk7:		.double 7.0
.Lk11:		.double 11.0
.Lk16:		.double 0.16666666666666666	/* 1/6 */
.Lg1p:		.double 0.1
.Lg2p:		.double 0.6
.Lg3p:		.double 0.3
.Lg1m:		.double 0.3
.Lg2m:		.double 0.6
.Lg3m:		.double 0.1

	.text
	.globl spark_weno
	.type spark_weno, @function

/*
 * WENOVAR off[, clamp]
 *   Reconstructs variable at byte offset off (= 8*v) for the current cell,
 *   stores u+ to qp and u- to qm, and clamps with clamp if provided.
 */
	.macro WENOVAR off, clamp=
	/* load stencil: a=q_{i-2}, b=q_{i-1}, c=q_i, d=q_{i+1}, e=q_{i+2} */
	movsd	\off(%rsi,%r11), %xmm2
	movsd	(\off+56)(%rsi,%r11), %xmm3
	movsd	(\off+112)(%rsi,%r11), %xmm4
	movsd	(\off+168)(%rsi,%r11), %xmm5
	movsd	(\off+224)(%rsi,%r11), %xmm6

	/* beta1 -> xmm7 */
	movapd	%xmm2, %xmm10
	movapd	%xmm3, %xmm11
	addsd	%xmm11, %xmm11
	subsd	%xmm11, %xmm10			/* a-2b */
	addsd	%xmm4, %xmm10			/* a-2b+c */
	mulsd	%xmm10, %xmm10
	mulsd	.Lk13_12(%rip), %xmm10
	movapd	%xmm2, %xmm11
	movapd	%xmm3, %xmm12
	addsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm12			/* 4b */
	subsd	%xmm12, %xmm11			/* a-4b */
	movapd	%xmm4, %xmm12
	mulsd	.Lk3(%rip), %xmm12		/* 3c */
	addsd	%xmm12, %xmm11			/* a-4b+3c */
	mulsd	%xmm11, %xmm11
	mulsd	.Lk025(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm7

	/* beta2 -> xmm8 */
	movapd	%xmm3, %xmm10
	movapd	%xmm4, %xmm11
	addsd	%xmm11, %xmm11
	subsd	%xmm11, %xmm10			/* b-2c */
	addsd	%xmm5, %xmm10			/* b-2c+d */
	mulsd	%xmm10, %xmm10
	mulsd	.Lk13_12(%rip), %xmm10
	movapd	%xmm3, %xmm11
	subsd	%xmm5, %xmm11			/* b-d */
	mulsd	%xmm11, %xmm11
	mulsd	.Lk025(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm8

	/* beta3 -> xmm9 */
	movapd	%xmm4, %xmm10
	movapd	%xmm5, %xmm11
	addsd	%xmm11, %xmm11
	subsd	%xmm11, %xmm10			/* c-2d */
	addsd	%xmm6, %xmm10			/* c-2d+e */
	mulsd	%xmm10, %xmm10
	mulsd	.Lk13_12(%rip), %xmm10
	movapd	%xmm4, %xmm11
	mulsd	.Lk3(%rip), %xmm11		/* 3c */
	movapd	%xmm5, %xmm12
	addsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm12			/* 4d */
	subsd	%xmm12, %xmm11			/* 3c-4d */
	addsd	%xmm6, %xmm11			/* 3c-4d+e */
	mulsd	%xmm11, %xmm11
	mulsd	.Lk025(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm9

	/* tau5 = |beta1 - beta3| -> xmm10 */
	movapd	%xmm7, %xmm10
	subsd	%xmm9, %xmm10
	movapd	%xmm9, %xmm11
	subsd	%xmm7, %xmm11
	maxsd	%xmm11, %xmm10

	/* q_k = 1 + tau5/(beta_k+eps) -> xmm11, xmm12, xmm13 */
	movapd	%xmm10, %xmm11
	movapd	%xmm7, %xmm12
	addsd	.Lkeps(%rip), %xmm12
	divsd	%xmm12, %xmm11
	addsd	.Lk1(%rip), %xmm11

	movapd	%xmm10, %xmm12
	movapd	%xmm8, %xmm13
	addsd	.Lkeps(%rip), %xmm13
	divsd	%xmm13, %xmm12
	addsd	.Lk1(%rip), %xmm12

	movapd	%xmm10, %xmm13
	movapd	%xmm9, %xmm0
	addsd	.Lkeps(%rip), %xmm0
	divsd	%xmm0, %xmm13
	addsd	.Lk1(%rip), %xmm13

	/* plus weights: alpha+ = g+ * q, normalized -> xmm7, xmm8, xmm9 */
	movapd	%xmm11, %xmm7
	mulsd	.Lg1p(%rip), %xmm7
	movapd	%xmm12, %xmm8
	mulsd	.Lg2p(%rip), %xmm8
	movapd	%xmm13, %xmm9
	mulsd	.Lg3p(%rip), %xmm9
	movapd	%xmm7, %xmm10
	addsd	%xmm8, %xmm10
	addsd	%xmm9, %xmm10
	divsd	%xmm10, %xmm7
	divsd	%xmm10, %xmm8
	divsd	%xmm10, %xmm9

	/* Sp = w1*N1 + w2*N2 + w3*N3 -> xmm10
	   N1 = 2a-7b+11c, N2 = -b+5c+2d, N3 = 2c+5d-e */
	movapd	%xmm2, %xmm0
	addsd	%xmm2, %xmm0			/* 2a */
	movapd	%xmm3, %xmm1
	mulsd	.Lk7(%rip), %xmm1		/* 7b */
	subsd	%xmm1, %xmm0
	movapd	%xmm4, %xmm1
	mulsd	.Lk11(%rip), %xmm1		/* 11c */
	addsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	movapd	%xmm0, %xmm10

	movapd	%xmm4, %xmm0
	mulsd	.Lk5(%rip), %xmm0		/* 5c */
	movapd	%xmm5, %xmm1
	addsd	%xmm1, %xmm1			/* 2d */
	addsd	%xmm1, %xmm0
	subsd	%xmm3, %xmm0			/* -b */
	mulsd	%xmm8, %xmm0
	addsd	%xmm0, %xmm10

	movapd	%xmm4, %xmm0
	addsd	%xmm4, %xmm0			/* 2c */
	movapd	%xmm5, %xmm1
	mulsd	.Lk5(%rip), %xmm1		/* 5d */
	addsd	%xmm1, %xmm0
	subsd	%xmm6, %xmm0			/* -e */
	mulsd	%xmm9, %xmm0
	addsd	%xmm0, %xmm10

	/* u+ = f/6 * Sp + (1-f)*c -> xmm10 */
	mulsd	%xmm14, %xmm10
	movapd	%xmm4, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	%xmm1, %xmm10

	/* minus weights: alpha- = g- * q, normalized -> xmm7, xmm8, xmm9 */
	movapd	%xmm11, %xmm7
	mulsd	.Lg1m(%rip), %xmm7
	movapd	%xmm12, %xmm8
	mulsd	.Lg2m(%rip), %xmm8
	movapd	%xmm13, %xmm9
	mulsd	.Lg3m(%rip), %xmm9
	movapd	%xmm7, %xmm0
	addsd	%xmm8, %xmm0
	addsd	%xmm9, %xmm0
	divsd	%xmm0, %xmm7
	divsd	%xmm0, %xmm8
	divsd	%xmm0, %xmm9

	/* Sm = v1*M1 + v2*M2 + v3*M3 -> xmm1
	   M1 = -a+5b+2c, M2 = 2b+5c-d, M3 = 11c-7d+2e */
	movapd	%xmm3, %xmm11
	mulsd	.Lk5(%rip), %xmm11		/* 5b */
	movapd	%xmm4, %xmm12
	addsd	%xmm4, %xmm12			/* 2c */
	addsd	%xmm12, %xmm11
	subsd	%xmm2, %xmm11			/* -a */
	mulsd	%xmm7, %xmm11
	movapd	%xmm11, %xmm1

	movapd	%xmm3, %xmm11
	addsd	%xmm3, %xmm11			/* 2b */
	movapd	%xmm4, %xmm12
	mulsd	.Lk5(%rip), %xmm12		/* 5c */
	addsd	%xmm12, %xmm11
	subsd	%xmm5, %xmm11			/* -d */
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm1

	movapd	%xmm4, %xmm11
	mulsd	.Lk11(%rip), %xmm11		/* 11c */
	movapd	%xmm5, %xmm12
	mulsd	.Lk7(%rip), %xmm12		/* 7d */
	subsd	%xmm12, %xmm11
	movapd	%xmm6, %xmm12
	addsd	%xmm6, %xmm12			/* 2e */
	addsd	%xmm12, %xmm11
	mulsd	%xmm9, %xmm11
	addsd	%xmm11, %xmm1

	/* u- = f/6 * Sm + (1-f)*c -> xmm1 */
	mulsd	%xmm14, %xmm1
	movapd	%xmm4, %xmm11
	mulsd	%xmm15, %xmm11
	addsd	%xmm11, %xmm1

	/* monotonicity: if (u+ - c)*(c - u-) <= 0 then u+ = u- = c */
	movapd	%xmm10, %xmm11
	subsd	%xmm4, %xmm11			/* u+ - c */
	movapd	%xmm4, %xmm12
	subsd	%xmm1, %xmm12			/* c - u- */
	mulsd	%xmm12, %xmm11
	xorpd	%xmm13, %xmm13
	comisd	%xmm13, %xmm11			/* compare product with 0 */
	ja	.Lkeep\@
	movapd	%xmm4, %xmm10
	movapd	%xmm4, %xmm1
.Lkeep\@:

	/* density / pressure floors */
	.ifnb \clamp
	maxsd	\clamp, %xmm10
	maxsd	\clamp, %xmm1
	.endif

	/* store: qp (u+) and qm (u-) */
	movsd	%xmm10, \off(%r8,%r11)
	movsd	%xmm1, \off(%r9,%r11)
	.endm

spark_weno:
	movsd	%xmm0, -8(%rsp)			/* smalldens (red zone) */
	movsd	%xmm1, -16(%rsp)		/* smallpres (red zone) */
	mov	%rcx, %r9			/* qm */
	test	%rdi, %rdi
	jle	.Lret
	xor	%eax, %eax			/* 8*i */
	xor	%r11d, %r11d			/* 56*i */

.Lcell:
	/* per-cell flat factors: xmm14 = f/6, xmm15 = 1-f */
	movsd	(%rdx,%rax), %xmm15
	movapd	%xmm15, %xmm14
	mulsd	.Lk16(%rip), %xmm14
	movsd	.Lk1(%rip), %xmm0
	subsd	%xmm15, %xmm0
	movapd	%xmm0, %xmm15

	WENOVAR 0,  -8(%rsp)			/* density: floor smalldens */
	WENOVAR 8
	WENOVAR 16
	WENOVAR 24
	WENOVAR 32, -16(%rsp)			/* pressure: floor smallpres */
	WENOVAR 40
	WENOVAR 48

	add	$8, %rax
	add	$56, %r11
	dec	%rdi
	jnz	.Lcell

.Lret:
	ret
	.size spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits
