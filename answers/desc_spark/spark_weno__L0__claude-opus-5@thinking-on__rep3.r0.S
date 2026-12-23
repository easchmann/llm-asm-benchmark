/* spark_weno: 5-point WENO reconstruction with flattening, AVX2 (no AVX-512) */
/* call-id: 719039 */

	.section .rodata
	.align 32
.LC_one:	.quad 0x3FF0000000000000, 0x3FF0000000000000
		.quad 0x3FF0000000000000, 0x3FF0000000000000
.LC_two:	.quad 0x4000000000000000, 0x4000000000000000
		.quad 0x4000000000000000, 0x4000000000000000
.LC_three:	.quad 0x4008000000000000, 0x4008000000000000
		.quad 0x4008000000000000, 0x4008000000000000
.LC_four:	.quad 0x4010000000000000, 0x4010000000000000
		.quad 0x4010000000000000, 0x4010000000000000
.LC_1312:	.quad 0x3FF1555555555555, 0x3FF1555555555555	/* 13.0/12.0 */
		.quad 0x3FF1555555555555, 0x3FF1555555555555
.LC_qtr:	.quad 0x3FD0000000000000, 0x3FD0000000000000	/* 0.25 */
		.quad 0x3FD0000000000000, 0x3FD0000000000000
.LC_eps:	.quad 0x38754484932D2E72, 0x38754484932D2E72	/* 1e-36 */
		.quad 0x38754484932D2E72, 0x38754484932D2E72
.LC_p1:		.quad 0x3FB999999999999A, 0x3FB999999999999A	/* 0.1 */
		.quad 0x3FB999999999999A, 0x3FB999999999999A
.LC_p6:		.quad 0x3FE3333333333333, 0x3FE3333333333333	/* 0.6 */
		.quad 0x3FE3333333333333, 0x3FE3333333333333
.LC_p3:		.quad 0x3FD3333333333333, 0x3FD3333333333333	/* 0.3 */
		.quad 0x3FD3333333333333, 0x3FD3333333333333
.LC_t26:	.quad 0x3FD5555555555555, 0x3FD5555555555555	/*  2.0/6.0 */
		.quad 0x3FD5555555555555, 0x3FD5555555555555
.LC_m76:	.quad 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB	/* -7.0/6.0 */
		.quad 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB
.LC_116:	.quad 0x3FFD555555555555, 0x3FFD555555555555	/* 11.0/6.0 */
		.quad 0x3FFD555555555555, 0x3FFD555555555555
.LC_m16:	.quad 0xBFC5555555555555, 0xBFC5555555555555	/* -1.0/6.0 */
		.quad 0xBFC5555555555555, 0xBFC5555555555555
.LC_56:		.quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB	/*  5.0/6.0 */
		.quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
.LC_zero:	.quad 0, 0, 0, 0
.LC_abs:	.quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
		.quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

	.text
	.globl spark_weno
	.type spark_weno, @function

/* void spark_weno(long n, const double *q, const double *flat,
                  double smalldens, double smallpres, double *qm, double *qp)
   rdi=n  rsi=q  rdx=flat  xmm0=smalldens  xmm1=smallpres  rcx=qm  r8=qp     */

spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	/* stash the floors in the red zone (leaf function, no calls) */
	vmovsd	%xmm0, -8(%rsp)
	vmovsd	%xmm1, -16(%rsp)

	vmovapd	.LC_one(%rip), %ymm15		/* 1.0 (kept live) */

	movq	%rsi, %r9			/* &Q(i-2,0) = q + 56*i   */
	movq	%rcx, %r10			/* qm + 56*i              */
	movq	%r8,  %r11			/* qp + 56*i              */

	.align	16
.Lcell:
	vbroadcastsd (%rdx), %ymm0		/* f = flat[i] */
	xorl	%eax, %eax			/* byte offset of chunk: 0 then 24 */

	.align	16
.Lchunk:
	/* ---- load the 5 stencil points (4 variables per lane) ---- */
	vmovupd	  0(%r9,%rax), %ymm1		/* s0 */
	vmovupd	 56(%r9,%rax), %ymm2		/* s1 */
	vmovupd	112(%r9,%rax), %ymm3		/* s2 */
	vmovupd	168(%r9,%rax), %ymm4		/* s3 */
	vmovupd	224(%r9,%rax), %ymm5		/* s4 */

	/* ymm14 = (1.0 - f) * s2   (shared by up and um) */
	vsubpd	%ymm0, %ymm15, %ymm14
	vmulpd	%ymm3, %ymm14, %ymm14

	/* ---------------- b1 ---------------- */
	vmulpd	.LC_two(%rip), %ymm2, %ymm6
	vsubpd	%ymm6, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm6		/* t = s0 - 2 s1 + s2 */
	vmulpd	.LC_four(%rip), %ymm2, %ymm7
	vsubpd	%ymm7, %ymm1, %ymm7
	vmulpd	.LC_three(%rip), %ymm3, %ymm8
	vaddpd	%ymm8, %ymm7, %ymm7		/* u = s0 - 4 s1 + 3 s2 */
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LC_1312(%rip), %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.LC_qtr(%rip), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6		/* b1 */

	/* ---------------- b2 ---------------- */
	vmulpd	.LC_two(%rip), %ymm3, %ymm7
	vsubpd	%ymm7, %ymm2, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7		/* t = s1 - 2 s2 + s3 */
	vsubpd	%ymm4, %ymm2, %ymm8		/* u = s1 - s3 */
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.LC_1312(%rip), %ymm7, %ymm7
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	.LC_qtr(%rip), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm7, %ymm7		/* b2 */

	/* ---------------- b3 ---------------- */
	vmulpd	.LC_two(%rip), %ymm4, %ymm8
	vsubpd	%ymm8, %ymm3, %ymm8
	vaddpd	%ymm5, %ymm8, %ymm8		/* t = s2 - 2 s3 + s4 */
	vmulpd	.LC_three(%rip), %ymm3, %ymm9
	vmulpd	.LC_four(%rip), %ymm4, %ymm10
	vsubpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm5, %ymm9, %ymm9		/* u = 3 s2 - 4 s3 + s4 */
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	.LC_1312(%rip), %ymm8, %ymm8
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	.LC_qtr(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8		/* b3 */

	/* ---- tau = |b1 - b3| ; bk = 1 + tau/(bk + 1e-36) ---- */
	vsubpd	%ymm8, %ymm6, %ymm9
	vandpd	.LC_abs(%rip), %ymm9, %ymm9	/* tau */

	vaddpd	.LC_eps(%rip), %ymm6, %ymm6
	vdivpd	%ymm6, %ymm9, %ymm6
	vaddpd	%ymm15, %ymm6, %ymm6		/* b1' */
	vaddpd	.LC_eps(%rip), %ymm7, %ymm7
	vdivpd	%ymm7, %ymm9, %ymm7
	vaddpd	%ymm15, %ymm7, %ymm7		/* b2' */
	vaddpd	.LC_eps(%rip), %ymm8, %ymm8
	vdivpd	%ymm8, %ymm9, %ymm8
	vaddpd	%ymm15, %ymm8, %ymm8		/* b3' */

	/* =============== up (right face) =============== */
	vmulpd	.LC_p1(%rip), %ymm6, %ymm10	/* a1 = 0.1 b1 */
	vmulpd	.LC_p6(%rip), %ymm7, %ymm11	/* a2 = 0.6 b2 */
	vmulpd	.LC_p3(%rip), %ymm8, %ymm12	/* a3 = 0.3 b3 */
	vaddpd	%ymm11, %ymm10, %ymm13
	vaddpd	%ymm12, %ymm13, %ymm13
	vdivpd	%ymm13, %ymm15, %ymm13		/* inv = 1/(a1+a2+a3) */
	vmulpd	%ymm13, %ymm10, %ymm10		/* inv*a1 */
	vmulpd	%ymm13, %ymm11, %ymm11		/* inv*a2 */
	vmulpd	%ymm13, %ymm12, %ymm12		/* inv*a3 */

	/* P1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
	vmulpd	.LC_t26(%rip), %ymm1, %ymm9
	vmulpd	.LC_m76(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm9, %ymm9
	vmulpd	.LC_116(%rip), %ymm3, %ymm13
	vaddpd	%ymm13, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm10, %ymm10
	/* P2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
	vmulpd	.LC_m16(%rip), %ymm2, %ymm9
	vmulpd	.LC_56(%rip),  %ymm3, %ymm13
	vaddpd	%ymm13, %ymm9, %ymm9
	vmulpd	.LC_t26(%rip), %ymm4, %ymm13
	vaddpd	%ymm13, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm11, %ymm11
	/* P3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
	vmulpd	.LC_t26(%rip), %ymm3, %ymm9
	vmulpd	.LC_56(%rip),  %ymm4, %ymm13
	vaddpd	%ymm13, %ymm9, %ymm9
	vmulpd	.LC_m16(%rip), %ymm5, %ymm13
	vaddpd	%ymm13, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm12, %ymm12

	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm12, %ymm10, %ymm10
	vmulpd	%ymm0,  %ymm10, %ymm10
	vaddpd	%ymm14, %ymm10, %ymm10		/* up = f*up + (1-f)*s2 */

	/* =============== um (left face) =============== */
	vmulpd	.LC_p3(%rip), %ymm6, %ymm11	/* a1 = 0.3 b1 */
	vmulpd	.LC_p6(%rip), %ymm7, %ymm12	/* a2 = 0.6 b2 */
	vmulpd	.LC_p1(%rip), %ymm8, %ymm13	/* a3 = 0.1 b3 */
	vaddpd	%ymm12, %ymm11, %ymm9
	vaddpd	%ymm13, %ymm9,  %ymm9
	vdivpd	%ymm9,  %ymm15, %ymm9		/* inv */
	vmulpd	%ymm9,  %ymm11, %ymm11
	vmulpd	%ymm9,  %ymm12, %ymm12
	vmulpd	%ymm9,  %ymm13, %ymm13

	/* R1 = -1/6 s0 + 5/6 s1 + 2/6 s2   (s0 dead afterwards) */
	vmulpd	.LC_m16(%rip), %ymm1, %ymm1
	vmulpd	.LC_56(%rip),  %ymm2, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	.LC_t26(%rip), %ymm3, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	%ymm1, %ymm11, %ymm11
	/* R2 = 2/6 s1 + 5/6 s2 - 1/6 s3   (s1 dead afterwards) */
	vmulpd	.LC_t26(%rip), %ymm2, %ymm2
	vmulpd	.LC_56(%rip),  %ymm3, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vmulpd	.LC_m16(%rip), %ymm4, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vmulpd	%ymm2, %ymm12, %ymm12
	/* R3 = 11/6 s2 - 7/6 s3 + 2/6 s4  (s3, s4 dead afterwards) */
	vmulpd	.LC_116(%rip), %ymm3, %ymm9
	vmulpd	.LC_m76(%rip), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm9, %ymm9
	vmulpd	.LC_t26(%rip), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm13, %ymm13

	vaddpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm13, %ymm11, %ymm11
	vmulpd	%ymm0,  %ymm11, %ymm11
	vaddpd	%ymm14, %ymm11, %ymm11		/* um = f*um + (1-f)*s2 */

	/* ---- if ((up-s2)*(s2-um) <= 0) up = um = s2 ---- */
	vsubpd	%ymm3,  %ymm10, %ymm9		/* up - s2 */
	vsubpd	%ymm11, %ymm3,  %ymm12		/* s2 - um */
	vmulpd	%ymm12, %ymm9,  %ymm9
	vcmppd	$2, .LC_zero(%rip), %ymm9, %ymm9	/* LE, ordered */
	vblendvpd %ymm9, %ymm3, %ymm10, %ymm10
	vblendvpd %ymm9, %ymm3, %ymm11, %ymm11

	vmovupd	%ymm10, (%r11,%rax)		/* qp */
	vmovupd	%ymm11, (%r10,%rax)		/* qm */

	testq	%rax, %rax
	jne	.Lchunk_done
	movl	$24, %eax			/* second chunk: v = 3..6 */
	jmp	.Lchunk
.Lchunk_done:

	/* ---- positivity floors on density and pressure ---- */
	vmovsd	-8(%rsp),  %xmm2		/* smalldens */
	vmovsd	-16(%rsp), %xmm3		/* smallpres */
	vmaxsd	(%r11),   %xmm2, %xmm4
	vmovsd	%xmm4, (%r11)
	vmaxsd	32(%r11), %xmm3, %xmm4
	vmovsd	%xmm4, 32(%r11)
	vmaxsd	(%r10),   %xmm2, %xmm4
	vmovsd	%xmm4, (%r10)
	vmaxsd	32(%r10), %xmm3, %xmm4
	vmovsd	%xmm4, 32(%r10)

	addq	$56, %r9
	addq	$56, %r10
	addq	$56, %r11
	addq	$8,  %rdx
	decq	%rdi
	jne	.Lcell

	vzeroupper
.Lret:
	ret
	.size spark_weno, .-spark_weno
	.section .note.GNU-stack,"",@progbits
