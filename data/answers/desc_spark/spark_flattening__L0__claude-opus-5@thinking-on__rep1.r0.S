	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* ---------------------------------------------------------------- */
/* scalar: compute f(ii) into %xmm4; pointer to cell ii in %rax     */
/* p = q + 56*(ii+3)                                                */
/*   PRES(ii)   = 32(p)   GAMC(ii)   = 40(p)                        */
/*   PRES(ii+1) = 88(p)   PRES(ii-1) = -24(p)                       */
/*   PRES(ii+2) = 144(p)  PRES(ii-2) = -80(p)                       */
/*   VELX(ii+1) = 64(p)   VELX(ii-1) = -48(p)                       */
/* clobbers xmm0-xmm6                                               */
/* ---------------------------------------------------------------- */
.macro FSCALAR
	vmovsd	88(%rax), %xmm0
	vsubsd	-24(%rax), %xmm0, %xmm0		/* dp  */
	vmovsd	144(%rax), %xmm1
	vsubsd	-80(%rax), %xmm1, %xmm1		/* dp2 */
	vandpd	.Labs(%rip), %xmm0, %xmm0	/* ad  */
	vandpd	.Labs(%rip), %xmm1, %xmm1	/* ad2 */
	vmaxsd	.Leps(%rip), %xmm1, %xmm1	/* ad2>1e-99 ? ad2 : 1e-99 */
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%rax), %xmm3
	vmulsd	32(%rax), %xmm3, %xmm3		/* gamc*pres */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.Lc085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4		/* 0.85 - beta */
	vdivsd	.Lc01(%rip), %xmm4, %xmm4	/* / (0.85-0.75) */
	vminsd	.Lone(%rip), %xmm4, %xmm4	/* f<1 ? f : 1 */
	vmaxsd	.Lzero(%rip), %xmm4, %xmm4	/* f>0 ? f : 0 */
	vmovsd	64(%rax), %xmm5
	vcomisd	-48(%rax), %xmm5		/* VELX(ii+1) ? VELX(ii-1) */
	jnb	91f				/* not less -> else   */
	jp	91f				/* unordered -> else  */
	vmovsd	.Lc075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6		/* 0.75 - z */
	vaddsd	%xmm6, %xmm6, %xmm6		/* / 0.5    */
	vminsd	.Lone(%rip), %xmm6, %xmm6	/* fz<1 ? fz : 1 */
	vmaxsd	%xmm6, %xmm4, %xmm4		/* f>fz ? f : fz */
	jmp	92f
91:	vmovsd	.Lone(%rip), %xmm4
92:
.endm

/* ---------------------------------------------------------------- */
/* vector: compute f(j..j+3) into \out ; %rax = q + 56*(j+3)        */
/* clobbers ymm2-ymm8                                               */
/* ---------------------------------------------------------------- */
.macro FBLOCK out
	/* pressure window: cells j-2 .. j+5 */
	vmovsd	-80(%rax), %xmm2
	vmovhpd	-24(%rax), %xmm2, %xmm2
	vmovsd	32(%rax), %xmm3
	vmovhpd	88(%rax), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2		/* A = P(j-2..j+1) */
	vmovsd	144(%rax), %xmm4
	vmovhpd	200(%rax), %xmm4, %xmm4
	vmovsd	256(%rax), %xmm5
	vmovhpd	312(%rax), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm4, %ymm4		/* B = P(j+2..j+5) */
	vperm2f128 $0x21, %ymm4, %ymm2, %ymm5		/* Pcen = P(ii)   */
	vshufpd	$5, %ymm5, %ymm2, %ymm6			/* Pm1  = P(ii-1) */
	vshufpd	$5, %ymm4, %ymm5, %ymm7			/* Pp1  = P(ii+1) */
	vsubpd	%ymm6, %ymm7, %ymm6			/* dp  */
	vsubpd	%ymm2, %ymm4, %ymm7			/* dp2 */
	vandpd	.Labs(%rip), %ymm6, %ymm6		/* ad  */
	vandpd	.Labs(%rip), %ymm7, %ymm7		/* ad2 */
	vmaxpd	.Leps(%rip), %ymm7, %ymm7		/* den */
	vdivpd	%ymm7, %ymm6, %ymm8			/* beta */
	/* gamma */
	vmovsd	40(%rax), %xmm2
	vmovhpd	96(%rax), %xmm2, %xmm2
	vmovsd	152(%rax), %xmm3
	vmovhpd	208(%rax), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2		/* GAMC(ii) */
	vmulpd	%ymm5, %ymm2, %ymm2			/* gamc*pres */
	vdivpd	%ymm2, %ymm6, %ymm2			/* z */
	vmovapd	.Lc085(%rip), %ymm3
	vsubpd	%ymm8, %ymm3, %ymm3			/* 0.85-beta */
	vdivpd	.Lc01(%rip), %ymm3, %ymm3		/* f */
	vminpd	.Lone(%rip), %ymm3, %ymm3
	vmaxpd	.Lzero(%rip), %ymm3, %ymm3
	vmovapd	.Lc075(%rip), %ymm4
	vsubpd	%ymm2, %ymm4, %ymm4			/* 0.75-z */
	vaddpd	%ymm4, %ymm4, %ymm4			/* /0.5   */
	vminpd	.Lone(%rip), %ymm4, %ymm4		/* fz     */
	vmaxpd	%ymm4, %ymm3, %ymm3			/* f_then */
	/* x-velocity: cells j-1 .. j+4 */
	vmovsd	-48(%rax), %xmm6
	vmovhpd	8(%rax), %xmm6, %xmm6
	vmovsd	64(%rax), %xmm7
	vmovhpd	120(%rax), %xmm7, %xmm7
	vmovsd	176(%rax), %xmm2
	vmovhpd	232(%rax), %xmm2, %xmm2
	vinsertf128 $1, %xmm7, %ymm6, %ymm6		/* VELX(ii-1) */
	vinsertf128 $1, %xmm2, %ymm7, %ymm7		/* VELX(ii+1) */
	vcmppd	$1, %ymm6, %ymm7, %ymm7			/* V+ < V- */
	vmovapd	.Lone(%rip), %ymm2
	vblendvpd %ymm7, %ymm3, %ymm2, \out
.endm

/* ---------------------------------------------------------------- */
/* void spark_flattening(long n, const double *q, double *flat)     */
/* rdi = n, rsi = q, rdx = flat                                     */
/* ---------------------------------------------------------------- */
spark_flattening:
	testq	%rdi, %rdi
	jle	.Ldone
	xorq	%r8, %r8			/* first index for scalar path */
	cmpq	$6, %rdi
	jl	.Lscalar

	/* number of vector output elements: 4*floor((n-2)/4) */
	leaq	-2(%rdi), %r9
	andq	$-4, %r9			/* r9 = 4*B >= 4 */

	leaq	112(%rsi), %rax			/* block 0: j = -1 */
	FBLOCK	%ymm0
	xorq	%rcx, %rcx
	.p2align 4
.Lvloop:
	addq	$224, %rax			/* next block of 4 cells */
	FBLOCK	%ymm1
	vperm2f128 $0x21, %ymm1, %ymm0, %ymm5	/* f(i+1) */
	vshufpd	$5, %ymm5, %ymm0, %ymm6		/* f(i)   */
	vminpd	%ymm6, %ymm0, %ymm6		/* min(f(i-1), f(i)) */
	vminpd	%ymm5, %ymm6, %ymm6		/* min(.., f(i+1))   */
	vmovupd	%ymm6, (%rdx,%rcx,8)
	vmovapd	%ymm1, %ymm0
	addq	$4, %rcx
	cmpq	%r9, %rcx
	jb	.Lvloop
	movq	%r9, %r8

.Lscalar:
	cmpq	%rdi, %r8
	jge	.Ldone
	.p2align 4
.Lsloop:
	imulq	$56, %r8, %rax
	addq	%rsi, %rax
	addq	$112, %rax			/* q + 56*((i-1)+3) */
	FSCALAR					/* f(i-1) */
	vmovapd	%xmm4, %xmm7
	addq	$56, %rax
	FSCALAR					/* f(i)   */
	vminsd	%xmm4, %xmm7, %xmm7
	addq	$56, %rax
	FSCALAR					/* f(i+1) */
	vminsd	%xmm4, %xmm7, %xmm7
	vmovsd	%xmm7, (%rdx,%r8,8)
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	spark_flattening, .-spark_flattening

/* ---------------------------------------------------------------- */
	.section .rodata
	.p2align 5
.Labs:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.p2align 5
.Lone:
	.quad	0x3ff0000000000000, 0x3ff0000000000000
	.quad	0x3ff0000000000000, 0x3ff0000000000000
	.p2align 5
.Lzero:
	.quad	0, 0, 0, 0
	.p2align 5
.Lc085:					/* 0.85 */
	.quad	0x3feb333333333333, 0x3feb333333333333
	.quad	0x3feb333333333333, 0x3feb333333333333
	.p2align 5
.Lc075:					/* 0.75 */
	.quad	0x3fe8000000000000, 0x3fe8000000000000
	.quad	0x3fe8000000000000, 0x3fe8000000000000
	.p2align 5
.Lc01:					/* 0.85 - 0.75 (exact double difference) */
	.quad	0x3fb9999999999998, 0x3fb9999999999998
	.quad	0x3fb9999999999998, 0x3fb9999999999998
	.p2align 5
.Leps:					/* 1e-99 */
	.double	1e-99, 1e-99, 1e-99, 1e-99

	.section	.note.GNU-stack,"",@progbits
