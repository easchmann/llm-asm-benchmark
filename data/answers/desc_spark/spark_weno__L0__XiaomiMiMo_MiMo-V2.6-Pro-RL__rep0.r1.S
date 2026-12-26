/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * SysV AMD64 ABI:
 *   rdi = n, rsi = q, rdx = flat,
 *   xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * WENO5 reconstruction of the seven primitive components of every cell.
 * Per cell the components are processed in three packed groups
 * (4 + 2 + 1 doubles) with SSE2/AVX/AVX2 only; no calls are made and no
 * fixed sizes are assumed.
 *
 * Every floating point operation is issued in exactly the same order as
 * in the C reference so that the results are reproducible.
 *
 * Register usage of the inner macro (call it "core"):
 *   sa..se : s0..s4          fx : flatness factor
 *   one    : 1.0 (all lanes) pv : up (qp) output
 *   mv     : um (qm) output
 *   ta,tb,tc,wa,wb,wc : temporaries
 */

/*--------------------------------------------------------------------
 * Macro: core sa,sb,sc,sd,se,fx,one,pv,mv,ta,tb,tc,wa,wb,wc
 *------------------------------------------------------------------*/
	.macro	core sa,sb,sc,sd,se,fx,one,pv,mv,ta,tb,tc,wa,wb,wc

	/* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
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
	vmulpd	.LCc025(%rip), \wb, \wb		/* 0.25*u*u */
	vaddpd	\wb, \wa, \ta			/* b1 */

	/* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
	vmulpd	.LCc2(%rip), \sc, \wa
	vsubpd	\wa, \sb, \wa
	vaddpd	\sd, \wa, \wa			/* t */
	vmulpd	\wa, \wa, \wa
	vmulpd	.LCc1312(%rip), \wa, \wa
	vsubpd	\sd, \sb, \wb			/* u = s1-s3 */
	vmulpd	\wb, \wb, \wb
	vmulpd	.LCc025(%rip), \wb, \wb
	vaddpd	\wb, \wa, \tb			/* b2 */

	/* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
	vmulpd	.LCc2(%rip), \sd, \wa
	vsubpd	\wa, \sc, \wa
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

	/* tau = |b1-b3| ;  b = 1 + tau/(b+1e-36) */
	vsubpd	\tc, \ta, \wa			/* b1-b3 */
	vandpd	.LCcabs(%rip), \wa, \wa		/* tau */
	vaddpd	.LCe36(%rip), \ta, \ta
	vdivpd	\ta, \wa, \ta			/* tau/(b1+eps) */
	vaddpd	.LCc1(%rip), \ta, \ta		/* b1 */
	vaddpd	.LCe36(%rip), \tb, \tb
	vdivpd	\tb, \wa, \tb
	vaddpd	.LCc1(%rip), \tb, \tb		/* b2 */
	vaddpd	.LCe36(%rip), \tc, \tc
	vdivpd	\tc, \wa, \tc
	vaddpd	.LCc1(%rip), \tc, \tc		/* b3 */

	/* ====================== up (qp) ====================== */
	vmulpd	.LCc01(%rip), \ta, \wa		/* a1 = 0.1*b1 */
	vmulpd	.LCc06(%rip), \tb, \wb		/* a2 = 0.6*b2 */
	vmulpd	.LCc03(%rip), \tc, \wc		/* a3 = 0.3*b3 */
	vaddpd	\wb, \wa, \mv
	vaddpd	\wc, \mv, \mv			/* a1+a2+a3 */
	vdivpd	\mv, \one, \mv			/* inv = 1/(a1+a2+a3) */
	vmulpd	\mv, \wa, \wa			/* w1 */
	vmulpd	\mv, \wb, \wb			/* w2 */
	vmulpd	\mv, \wc, \wc			/* w3 */

	/* P1 = (2/6*s0 + -7/6*s1) + 11/6*s2 */
	vmulpd	.LCc26(%rip), \sa, \mv
	vmulpd	.LCcm76(%rip), \sb, \pv
	vaddpd	\pv, \mv, \mv
	vmulpd	.LCc116(%rip), \sc, \pv
	vaddpd	\pv, \mv, \mv			/* P1 */
	vmulpd	\wa, \mv, \pv			/* up = w1*P1 */

	/* P2 = (-1/6*s1 + 5/6*s2) + 2/6*s3 */
	vmulpd	.LCcm16(%rip), \sb, \mv
	vmulpd	.LCc56(%rip), \sc, \wa		/* \wa free now */
	vaddpd	\wa, \mv, \mv
	vmulpd	.LCc26(%rip), \sd, \wa
	vaddpd	\wa, \mv, \mv			/* P2 */
	vmulpd	\wb, \mv, \mv			/* w2*P2 */
	vaddpd	\mv, \pv, \pv			/* up = w1*P1 + w2*P2 */

	/* P3 = (2/6*s2 + 5/6*s3) + -1/6*s4 */
	vmulpd	.LCc26(%rip), \sc, \mv
	vmulpd	.LCc56(%rip), \sd, \wa
	vaddpd	\wa, \mv, \mv
	vmulpd	.LCcm16(%rip), \se, \wa
	vaddpd	\wa, \mv, \mv			/* P3 */
	vmulpd	\wc, \mv, \mv			/* w3*P3 */
	vaddpd	\mv, \pv, \pv			/* up */

	/* up = f*up + (1-f)*s2 */
	vmulpd	\fx, \pv, \mv			/* f*up */
	vsubpd	\fx, \one, \pv			/* 1-f */
	vmulpd	\sc, \pv, \pv			/* (1-f)*s2 */
	vaddpd	\mv, \pv, \pv			/* up */

	/* ====================== um (qm) ====================== */
	vmulpd	.LCc03(%rip), \ta, \wa		/* a1 = 0.3*b1 */
	vmulpd	.LCc06(%rip), \tb, \wb		/* a2 = 0.6*b2 */
	vmulpd	.LCc01(%rip), \tc, \wc		/* a3 = 0.1*b3 */
	vaddpd	\wb, \wa, \mv
	vaddpd	\wc, \mv, \mv			/* a1+a2+a3 */
	vdivpd	\mv, \one, \mv			/* inv */
	vmulpd	\mv, \wa, \wa			/* w1 */
	vmulpd	\mv, \wb, \wb			/* w2 */
	vmulpd	\mv, \wc, \wc			/* w3 */

	/* P1 = (-1/6*s0 + 5/6*s1) + 2/6*s2 */
	vmulpd	.LCcm16(%rip), \sa, \tb
	vmulpd	.LCc56(%rip), \sb, \ta
	vaddpd	\ta, \tb, \tb
	vmulpd	.LCc26(%rip), \sc, \ta
	vaddpd	\ta, \tb, \tb			/* P1 */
	vmulpd	\wa, \tb, \mv			/* um = w1*P1 */

	/* P2 = (2/6*s1 + 5/6*s2) + -1/6*s3 */
	vmulpd	.LCc26(%rip), \sb, \tb
	vmulpd	.LCc56(%rip), \sc, \ta
	vaddpd	\ta, \tb, \tb
	vmulpd	.LCcm16(%rip), \sd, \ta
	vaddpd	\ta, \tb, \tb			/* P2 */
	vmulpd	\wb, \tb, \tb			/* w2*P2 */
	vaddpd	\tb, \mv, \mv

	/* P3 = (11/6*s2 + -7/6*s3) + 2/6*s4 */
	vmulpd	.LCc116(%rip), \sc, \tb
	vmulpd	.LCcm76(%rip), \sd, \ta
	vaddpd	\ta, \tb, \tb
	vmulpd	.LCc26(%rip), \se, \ta
	vaddpd	\ta, \tb, \tb			/* P3 */
	vmulpd	\wc, \tb, \tb			/* w3*P3 */
	vaddpd	\tb, \mv, \mv			/* um */

	/* um = f*um + (1-f)*s2 */
	vmulpd	\fx, \mv, \ta			/* f*um */
	vsubpd	\fx, \one, \tb			/* 1-f */
	vmulpd	\sc, \tb, \tb			/* (1-f)*s2 */
	vaddpd	\ta, \tb, \mv			/* um */

	/* if ((up-s2)*(s2-um) <= 0) then up = um = s2 */
	vsubpd	\sc, \pv, \wa			/* up - s2 */
	vsubpd	\mv, \sc, \wb			/* s2 - um */
	vmulpd	\wb, \wa, \wa			/* product */
	vcmppd	$0x12, .LCczero(%rip), \wa, \wc	/* mask = (product <= 0) */
	vblendvpd \wc, \sc, \pv, \pv		/* up = mask ? s2 : up */
	vblendvpd \wc, \sc, \mv, \mv		/* um = mask ? s2 : um */
	.endm

/*--------------------------------------------------------------------*/
	.text
	.p2align 5
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	subq	$16, %rsp
	vmovsd	%xmm0, (%rsp)			/* smalldens */
	vmovsd	%xmm1, 8(%rsp)			/* smallpres */
	vbroadcastsd	.LCc1(%rip), %ymm15	/* 1.0 in every lane */

	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Lloop:
	/* ------------- variables 0..3 (4 doubles) ---------------- */
	vbroadcastsd	(%rdx), %ymm5		/* flat[i] */
	vmovupd	(%rsi), %ymm0			/* s0: cell i-2 */
	vmovupd	56(%rsi), %ymm1			/* s1: cell i-1 */
	vmovupd	112(%rsi), %ymm2		/* s2: cell i   */
	vmovupd	168(%rsi), %ymm3		/* s3: cell i+1 */
	vmovupd	224(%rsi), %ymm4		/* s4: cell i+2 */

	core	%ymm0,%ymm1,%ymm2,%ymm3,%ymm4,%ymm5,%ymm15,%ymm6,%ymm7,%ymm8,%ymm9,%ymm10,%ymm11,%ymm12,%ymm13

	vmovupd	%ymm6, (%r8)			/* qp[7i+0..3] */
	vmovupd	%ymm7, (%rcx)			/* qm[7i+0..3] */

	/* ------------- variables 4,5 (2 doubles) ---------------- */
	vmovddup	(%rdx), %xmm5		/* flat[i] in both lanes */
	vmovupd	32(%rsi), %xmm0
	vmovupd	88(%rsi), %xmm1
	vmovupd	144(%rsi), %xmm2
	vmovupd	200(%rsi), %xmm3
	vmovupd	256(%rsi), %xmm4

	core	%xmm0,%xmm1,%xmm2,%xmm3,%xmm4,%xmm5,%xmm15,%xmm6,%xmm7,%xmm8,%xmm9,%xmm10,%xmm11,%xmm12,%xmm13

	vmovupd	%xmm6, 32(%r8)			/* qp[7i+4,5] */
	vmovupd	%xmm7, 32(%rcx)			/* qm[7i+4,5] */

	/* ------------- variable 6 (1 double) -------------------- */
	vmovsd	48(%rsi), %xmm0
	vmovsd	104(%rsi), %xmm1
	vmovsd	160(%rsi), %xmm2
	vmovsd	216(%rsi), %xmm3
	vmovsd	272(%rsi), %xmm4
	vmovsd	(%rdx), %xmm5			/* flat[i] */

	core	%xmm0,%xmm1,%xmm2,%xmm3,%xmm4,%xmm5,%xmm15,%xmm6,%xmm7,%xmm8,%xmm9,%xmm10,%xmm11,%xmm12,%xmm13

	vmovsd	%xmm6, 48(%r8)			/* qp[7i+6] */
	vmovsd	%xmm7, 48(%rcx)			/* qm[7i+6] */

	/* ------------- floors on density and pressure ----------- */
	vmovsd	(%rsp), %xmm1			/* smalldens */
	vmovsd	8(%rsp), %xmm2			/* smallpres */

	vmovsd	(%r8), %xmm0			/* qp[DENS] */
	vcmpsd	$0x11, %xmm1, %xmm0, %xmm3	/* x < smalldens ? */
	vblendvpd %xmm3, %xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	vmovsd	32(%r8), %xmm0			/* qp[PRES] */
	vcmpsd	$0x11, %xmm2, %xmm0, %xmm3	/* x < smallpres ? */
	vblendvpd %xmm3, %xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r8)

	vmovsd	(%rcx), %xmm0			/* qm[DENS] */
	vcmpsd	$0x11, %xmm1, %xmm0, %xmm3
	vblendvpd %xmm3, %xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)

	vmovsd	32(%rcx), %xmm0			/* qm[PRES] */
	vcmpsd	$0x11, %xmm2, %xmm0, %xmm3
	vblendvpd %xmm3, %xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%rcx)

	/* ------------- next cell --------------------------------- */
	addq	$56, %rsi			/* q    += 7 doubles */
	addq	$8, %rdx			/* flat += 1 double  */
	addq	$56, %rcx			/* qm   += 7 doubles */
	addq	$56, %r8			/* qp   += 7 doubles */
	decq	%rdi
	jnz	.Lloop

.Ldone:
	addq	$16, %rsp
	ret
	.size	spark_weno, .-spark_weno

/*--------------------------------------------------------------------
 * Constant pool: four identical doubles per entry so that the same
 * address works for 128- and 256-bit accesses.
 *------------------------------------------------------------------*/
	.section	.rodata
	.p2align 5
.LCc2:					/* 2.0 */
	.quad	0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
	.p2align 5
.LCc3:					/* 3.0 */
	.quad	0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
	.p2align 5
.LCc4:					/* 4.0 */
	.quad	0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000
	.p2align 5
.LCc1312:				/* 13.0/12.0 */
	.quad	0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555
	.p2align 5
.LCc025:				/* 0.25 */
	.quad	0x3FD0000000000000, 0x3FD0000000000000, 0x3FD0000000000000, 0x3FD0000000000000
	.p2align 5
.LCc1:					/* 1.0 */
	.quad	0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000
	.p2align 5
.LCe36:					/* 1e-36 */
	.double	1e-36, 1e-36, 1e-36, 1e-36
	.p2align 5
.LCcabs:				/* absolute value mask */
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.p2align 5
.LCc01:					/* 0.1 */
	.quad	0x3FB999999999999A, 0x3FB999999999999A, 0x3FB999999999999A, 0x3FB999999999999A
	.p2align 5
.LCc06:					/* 0.6 */
	.quad	0x3FE3333333333333, 0x3FE3333333333333, 0x3FE3333333333333, 0x3FE3333333333333
	.p2align 5
.LCc03:					/* 0.3 */
	.quad	0x3FD3333333333333, 0x3FD3333333333333, 0x3FD3333333333333, 0x3FD3333333333333
	.p2align 5
.LCc26:					/* 2.0/6.0 */
	.quad	0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555
	.p2align 5
.LCc56:					/* 5.0/6.0 */
	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
	.p2align 5
.LCc116:				/* 11.0/6.0 */
	.quad	0x3FFD555555555555, 0x3FFD555555555555, 0x3FFD555555555555, 0x3FFD555555555555
	.p2align 5
.LCcm16:				/* -1.0/6.0 */
	.quad	0xBFC5555555555555, 0xBFC5555555555555, 0xBFC5555555555555, 0xBFC5555555555555
	.p2align 5
.LCcm76:				/* -7.0/6.0 */
	.quad	0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB
	.p2align 5
.LCczero:				/* 0.0 */
	.quad	0, 0, 0, 0

	.section	.note.GNU-stack,"",@progbits
