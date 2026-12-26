/*
 * spark_weno: 5-point WENO reconstruction of primitive variables.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * SysV ABI: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *           rcx=qm, r8=qp
 *
 * Uses only SSE2/AVX/AVX2 (no AVX-512) and calls nothing.
 * All arithmetic is performed in the same order as the C source so
 * results match (up to the usual IEEE round-to-nearest ties).
 */

#define NSD 7		/* values per cell */

/*----------------------------------------------------------------------
 * Macro: WENO up/down values for one variable (or a pair / quad of
 * variables, when given xmm or ymm registers).
 *
 *   sa, sb, sc, sd, se : s0..s4   (stencil)
 *   fx                 : flatness factor (broadcast)
 *   pv                 : qp value (output, "up")
 *   mv                 : qm value (output, "um")
 *   ta, tb, tc         : temporaries
 *   wa, wb, wc         : temporaries
 *
 * Constants (4 copies each, 32 bytes) live in .rodata below.
 *--------------------------------------------------------------------*/
	.macro	weno_core sa,sb,sc,sd,se,fx,pv,mv,ta,tb,tc,wa,wb,wc

	/* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
	vmulpd	.LCc2(%rip), \sb, \wa		/* 2*s1 */
	vsubpd	\wa, \sa, \wa			/* s0-2*s1 */
	vaddpd	\sc, \wa, \wa			/* t */
	vmulpd	\wa, \wa, \wa			/* t*t */
	vmulpd	.LCc1312(%rip), \wa, \wa	/* 13/12*t*t */
	vmulpd	.LCc4(%rip), \sb, \wb		/* 4*s1 */
	vsubpd	\wb, \sa, \wb			/* s0-4*s1 */
	vmulpd	.LCc3(%rip), \sc, \wc		/* 3*s2 */
	vaddpd	\wc, \wb, \wb			/* u */
	vmulpd	\wb, \wb, \wb			/* u*u */
	vmulpd	.LCc025(%rip), \wb, \wb		/* .25*u*u */
	vaddpd	\wb, \wa, \ta			/* b1 */

	/* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
	vmulpd	.LCc2(%rip), \sc, \wa		/* 2*s2 */
	vsubpd	\wa, \sb, \wa			/* s1-2*s2 */
	vaddpd	\sd, \wa, \wa			/* t */
	vmulpd	\wa, \wa, \wa
	vmulpd	.LCc1312(%rip), \wa, \wa
	vsubpd	\sd, \sb, \wb			/* u = s1-s3 */
	vmulpd	\wb, \wb, \wb
	vmulpd	.LCc025(%rip), \wb, \wb
	vaddpd	\wb, \wa, \tb			/* b2 */

	/* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
	vmulpd	.LCc2(%rip), \sd, \wa		/* 2*s3 */
	vsubpd	\wa, \sc, \wa			/* s2-2*s3 */
	vaddpd	\se, \wa, \wa			/* t */
	vmulpd	\wa, \wa, \wa
	vmulpd	.LCc1312(%rip), \wa, \wa
	vmulpd	.LCc3(%rip), \sc, \wb		/* 3*s2 */
	vmulpd	.LCc4(%rip), \sd, \wc		/* 4*s3 */
	vsubpd	\wc, \wb, \wb			/* 3*s2-4*s3 */
	vaddpd	\se, \wb, \wb			/* u */
	vmulpd	\wb, \wb, \wb
	vmulpd	.LCc025(%rip), \wb, \wb
	vaddpd	\wb, \wa, \tc			/* b3 */

	/* ---- tau = |b1-b3| ;  b* = 1 + tau/(b*+1e-36) ---- */
	vsubpd	\tc, \ta, \wa			/* b1-b3 */
	vandpd	.LCcabs(%rip), \wa, \wa		/* tau */
	vaddpd	.LCe36(%rip), \ta, \ta
	vdivpd	\ta, \wa, \ta			/* tau/(b1+eps) */
	vaddpd	.LCc1(%rip), \ta, \ta
	vaddpd	.LCe36(%rip), \tb, \tb
	vdivpd	\tb, \wa, \tb
	vaddpd	.LCc1(%rip), \tb, \tb
	vaddpd	.LCe36(%rip), \tc, \tc
	vdivpd	\tc, \wa, \tc
	vaddpd	.LCc1(%rip), \tc, \tc

	/* ---- weights (up) : .1*b1, .6*b2, .3*b3 ; (dn) : .3*b1, .6*b2, .1*b3 */
	vmulpd	.LCc01(%rip), \ta, \wa		/* a1(up) */
	vmulpd	.LCc06(%rip), \tb, \wb		/* a2 (shared) */
	vmulpd	.LCc03(%rip), \tc, \wc		/* a3(up) */
	vmulpd	.LCc03(%rip), \ta, \tb		/* a1(dn) */
	vmulpd	.LCc01(%rip), \tc, \ta		/* a3(dn) */

	/* ============================ up (qp) ============================ */
	vaddpd	\wb, \wa, \tc			/* a1+a2 */
	vaddpd	\wc, \tc, \tc			/* +a3 */
	vdivpd	\tc, .LCc1(%rip), \tc		/* inv = 1/sum */
	vmulpd	\tc, \wa, \wa			/* w1 = inv*a1 */
	vmulpd	\tc, \wb, \mv			/* w2 = inv*a2 (temp) */
	vmulpd	\tc, \wc, \wc			/* w3 = inv*a3 */

	/*  P2 = ((-1/6)*s1 + (5/6)*s2) + (2/6)*s3 ;  pv = w2*P2  */
	vmulpd	.LCcm16(%rip), \sb, \tc
	vmulpd	.LCc56(%rip), \sc, \pv
	vaddpd	\pv, \tc, \tc
	vmulpd	.LCc26(%rip), \sd, \pv
	vaddpd	\pv, \tc, \tc
	vmulpd	\tc, \mv, \pv

	/*  P1 = ((2/6)*s0 + (-7/6)*s1) + (11/6)*s2 ;  pv += w1*P1 */
	vmulpd	.LCc26(%rip), \sa, \tc
	vmulpd	.LCcm76(%rip), \sb, \mv
	vaddpd	\mv, \tc, \tc
	vmulpd	.LCc116(%rip), \sc, \mv
	vaddpd	\mv, \tc, \tc
	vmulpd	\tc, \wa, \tc
	vaddpd	\tc, \pv, \pv

	/*  P3 = ((2/6)*s2 + (5/6)*s3) + (-1/6)*s4 ;  pv += w3*P3 */
	vmulpd	.LCc26(%rip), \sc, \tc
	vmulpd	.LCc56(%rip), \sd, \mv
	vaddpd	\mv, \tc, \tc
	vmulpd	.LCcm16(%rip), \se, \mv
	vaddpd	\mv, \tc, \tc
	vmulpd	\tc, \wc, \tc
	vaddpd	\tc, \pv, \pv

	/*  pv = f*pv + (1-f)*s2  */
	vmulpd	\fx, \pv, \tc
	vsubpd	\fx, .LCc1(%rip), \mv		/* 1-f */
	vmulpd	\sc, \mv, \mv			/* (1-f)*s2 */
	vaddpd	\mv, \tc, \pv

	/* ============================ um (qm) ============================ */
	vaddpd	\wb, \tb, \tc			/* a1+a2 */
	vaddpd	\ta, \tc, \tc			/* +a3 */
	vdivpd	\tc, .LCc1(%rip), \tc		/* inv */
	vmulpd	\tc, \tb, \tb			/* w1 */
	vmulpd	\tc, \wb, \wb			/* w2 */
	vmulpd	\tc, \ta, \ta			/* w3 */

	/*  P2 = ((2/6)*s1 + (5/6)*s2) + (-1/6)*s3 ;  mv = w2*P2  */
	vmulpd	.LCc26(%rip), \sb, \tc
	vmulpd	.LCc56(%rip), \sc, \wa
	vaddpd	\wa, \tc, \tc
	vmulpd	.LCcm16(%rip), \sd, \wa
	vaddpd	\wa, \tc, \tc
	vmulpd	\tc, \wb, \mv

	/*  P1 = ((-1/6)*s0 + (5/6)*s1) + (2/6)*s2 ;  mv += w1*P1 */
	vmulpd	.LCcm16(%rip), \sa, \tc
	vmulpd	.LCc56(%rip), \sb, \wa
	vaddpd	\wa, \tc, \tc
	vmulpd	.LCc26(%rip), \sc, \wa
	vaddpd	\wa, \tc, \tc
	vmulpd	\tc, \tb, \tc
	vaddpd	\tc, \mv, \mv

	/*  P3 = ((11/6)*s2 + (-7/6)*s3) + (2/6)*s4 ;  mv += w3*P3 */
	vmulpd	.LCc116(%rip), \sc, \tc
	vmulpd	.LCcm76(%rip), \sd, \wa
	vaddpd	\wa, \tc, \tc
	vmulpd	.LCc26(%rip), \se, \wa
	vaddpd	\wa, \tc, \tc
	vmulpd	\tc, \ta, \tc
	vaddpd	\tc, \mv, \mv

	/*  mv = f*mv + (1-f)*s2  */
	vmulpd	\fx, \mv, \tc
	vsubpd	\fx, .LCc1(%rip), \wa
	vmulpd	\sc, \wa, \wa
	vaddpd	\wa, \tc, \mv

	/* ============ monotonicity: if ((up-s2)*(s2-um) <= 0) -> s2 ======= */
	vsubpd	\sc, \pv, \tc			/* up - s2 */
	vsubpd	\mv, \sc, \wa			/* s2 - um  */
	vmulpd	\wa, \tc, \wa			/* product  */
	vcmppd	$0x12, .LCczero(%rip), \wa, \wa	/* mask = (product <= 0) */
	vblendvpd \wa, \sc, \pv, \pv		/* pv = mask ? s2 : pv */
	vblendvpd \wa, \sc, \mv, \mv		/* mv = mask ? s2 : mv */
	.endm

/*--------------------------------------------------------------------*/
	.text
	.p2align 5
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	vmovsd	%xmm0, %xmm14			/* smalldens */
	vmovsd	%xmm1, %xmm15			/* smallpres */

	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Lloop:
	/* ---------- variables 0..3 (four at a time, 32 byte accesses) --- */
	vbroadcastsd	(%rdx), %ymm5		/* flat[i] */
	vmovupd	(%rsi), %ymm0			/* s0: cell i-2, v=0..3 */
	vmovupd	56(%rsi), %ymm1			/* s1: cell i-1        */
	vmovupd	112(%rsi), %ymm2		/* s2: cell i          */
	vmovupd	168(%rsi), %ymm3		/* s3: cell i+1        */
	vmovupd	224(%rsi), %ymm4		/* s4: cell i+2        */

	weno_core	%ymm0,%ymm1,%ymm2,%ymm3,%ymm4,%ymm5,%ymm6,%ymm7,%ymm8,%ymm9,%ymm10,%ymm11,%ymm12,%ymm13

	vmovupd	%ymm6, (%r8)			/* qp[7i+0..3] */
	vmovupd	%ymm7, (%rcx)			/* qm[7i+0..3] */

	/* ---------- variables 4,5 (two at a time, 16 byte accesses) ---- */
	vmovddup	(%rdx), %xmm5		/* [f,f] */
	vmovupd	32(%rsi), %xmm0
	vmovupd	88(%rsi), %xmm1
	vmovupd	144(%rsi), %xmm2
	vmovupd	200(%rsi), %xmm3
	vmovupd	256(%rsi), %xmm4

	weno_core	%xmm0,%xmm1,%xmm2,%xmm3,%xmm4,%xmm5,%xmm6,%xmm7,%xmm8,%xmm9,%xmm10,%xmm11,%xmm12,%xmm13

	vmovupd	%xmm6, 32(%r8)			/* qp[7i+4,5] */
	vmovupd	%xmm7, 32(%rcx)			/* qm[7i+4,5] */

	/* ---------- variable 6 (single, 8 byte accesses) -------------- */
	vmovsd	48(%rsi), %xmm0
	vmovsd	104(%rsi), %xmm1
	vmovsd	160(%rsi), %xmm2
	vmovsd	216(%rsi), %xmm3
	vmovsd	272(%rsi), %xmm4
	vmovsd	(%rdx), %xmm5			/* flat[i] */

	weno_core	%xmm0,%xmm1,%xmm2,%xmm3,%xmm4,%xmm5,%xmm6,%xmm7,%xmm8,%xmm9,%xmm10,%xmm11,%xmm12,%xmm13

	vmovsd	%xmm6, 48(%r8)			/* qp[7i+6] */
	vmovsd	%xmm7, 48(%rcx)			/* qm[7i+6] */

	/* ---------- floors: density >= smalldens, pressure >= smallpres - */
	vmovsd	(%r8), %xmm0
	vcmpsd	$0x11, %xmm14, %xmm0, %xmm1	/* x < smalldens ? */
	vblendvpd %xmm1, %xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	vmovsd	32(%r8), %xmm0
	vcmpsd	$0x11, %xmm15, %xmm0, %xmm1	/* x < smallpres ? */
	vblendvpd %xmm1, %xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r8)

	vmovsd	(%rcx), %xmm0
	vcmpsd	$0x11, %xmm14, %xmm0, %xmm1
	vblendvpd %xmm1, %xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)

	vmovsd	32(%rcx), %xmm0
	vcmpsd	$0x11, %xmm15, %xmm0, %xmm1
	vblendvpd %xmm1, %xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%rcx)

	/* ---------- next cell ---------------------------------------- */
	addq	$56, %rsi			/* q    += 7 doubles */
	addq	$8, %rdx			/* flat += 1 double  */
	addq	$56, %rcx			/* qm   += 7 doubles */
	addq	$56, %r8			/* qp   += 7 doubles */
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret
	.size	spark_weno, .-spark_weno

/*--------------------------------------------------------------------
 * Constant pools.  Every constant consists of four identical doubles
 * (32 bytes) so that a single address serves 128- and 256-bit
 * accesses.  The bit patterns are the correctly rounded IEEE-754
 * values of the constants used in the C code.
 *------------------------------------------------------------------*/
	.section .rodata
	.p2align 5
.LCc2:	.quad	0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
	.p2align 5
.LCc3:	.quad	0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
	.p2align 5
.LCc4:	.quad	0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000
	.p2align 5
.LCc1312: /* 13/12 */
	.quad	0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555
	.p2align 5
.LCc025: /* 0.25 */
	.quad	0x3FD0000000000000, 0x3FD0000000000000, 0x3FD0000000000000, 0x3FD0000000000000
	.p2align 5
.LCc1:	/* 1.0 */
	.quad	0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000
	.p2align 5
.LCc01: /* 0.1 */
	.quad	0x3FB999999999999A, 0x3FB999999999999A, 0x3FB999999999999A, 0x3FB999999999999A
	.p2align 5
.LCc06: /* 0.6 */
	.quad	0x3FE3333333333333, 0x3FE3333333333333, 0x3FE3333333333333, 0x3FE3333333333333
	.p2align 5
.LCc03: /* 0.3 */
	.quad	0x3FD3333333333333, 0x3FD3333333333333, 0x3FD3333333333333, 0x3FD3333333333333
	.p2align 5
.LCc26: /* 2/6 */
	.quad	0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555
	.p2align 5
.LCcm76: /* -7/6 */
	.quad	0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB
	.p2align 5
.LCc116: /* 11/6 */
	.quad	0x3FFD555555555555, 0x3FFD555555555555, 0x3FFD555555555555, 0x3FFD555555555555
	.p2align 5
.LCcm16: /* -1/6 */
	.quad	0xBFC5555555555555, 0xBFC5555555555555, 0xBFC5555555555555, 0xBFC5555555555555
	.p2align 5
.LCc56: /* 5/6 */
	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
	.p2align 5
.LCcabs: /* abs() mask */
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.p2align 5
.LCczero:
	.quad	0, 0, 0, 0
	.p2align 5
.LCe36: /* 1e-36 */
	.double	1e-36, 1e-36, 1e-36, 1e-36

	.section	.note.GNU-stack,"",@progbits
