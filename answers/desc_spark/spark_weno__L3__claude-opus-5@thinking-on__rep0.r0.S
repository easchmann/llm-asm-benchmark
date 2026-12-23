/* spark_weno: fifth-order WENO-Z face reconstruction (x86-64, AVX/AVX2) */

	.section .rodata
	.p2align 5
.LC13_12:				/* 13/12 */
	.quad	0x3FF1555555555555
	.quad	0x3FF1555555555555
	.quad	0x3FF1555555555555
	.quad	0x3FF1555555555555
	.p2align 5
.LC025:
	.double	0.25, 0.25, 0.25, 0.25
	.p2align 5
.LC3:
	.double	3.0, 3.0, 3.0, 3.0
	.p2align 5
.LC4:
	.double	4.0, 4.0, 4.0, 4.0
	.p2align 5
.LC5:
	.double	5.0, 5.0, 5.0, 5.0
	.p2align 5
.LC6:
	.double	6.0, 6.0, 6.0, 6.0
	.p2align 5
.LC7:
	.double	7.0, 7.0, 7.0, 7.0
	.p2align 5
.LC11:
	.double	11.0, 11.0, 11.0, 11.0
	.p2align 5
.LCONE:
	.double	1.0, 1.0, 1.0, 1.0
	.p2align 5
.LCEPS:
	.double	1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
	.p2align 5
.LC01:
	.double	0.1, 0.1, 0.1, 0.1
	.p2align 5
.LC06:
	.double	0.6, 0.6, 0.6, 0.6
	.p2align 5
.LC03:
	.double	0.3, 0.3, 0.3, 0.3
	.p2align 5
.LCABS:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF

	.text

/*
 * Register use inside a group:
 *   ymm0..ymm4 : s0..s4
 *   ymm5,ymm6  : scratch
 *   ymm7       : flat[i] broadcast
 *   ymm8..10   : b1,b2,b3 then c1,c2,c3
 *   ymm11      : left face (qm)
 *   ymm12,13,14: scratch (weights, sum)
 *   ymm15      : right face (qp)
 *
 * \off is the byte offset of the first of the four variables inside a cell.
 */
.macro	WGROUP off
	vmovupd	\off+0(%rsi), %ymm0		/* s0 = cell i-2 */
	vmovupd	\off+56(%rsi), %ymm1		/* s1 = cell i-1 */
	vmovupd	\off+112(%rsi), %ymm2		/* s2 = cell i   */
	vmovupd	\off+168(%rsi), %ymm3		/* s3 = cell i+1 */
	vmovupd	\off+224(%rsi), %ymm4		/* s4 = cell i+2 */

	/* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
	vaddpd	%ymm1, %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC13_12(%rip), %ymm5, %ymm8
	vmulpd	.LC4(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm0, %ymm6
	vmulpd	.LC3(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LC025(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm8, %ymm8

	/* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
	vaddpd	%ymm2, %ymm2, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC13_12(%rip), %ymm5, %ymm9
	vsubpd	%ymm3, %ymm1, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LC025(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm9, %ymm9

	/* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
	vaddpd	%ymm3, %ymm3, %ymm5
	vsubpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC13_12(%rip), %ymm5, %ymm10
	vmulpd	.LC3(%rip), %ymm2, %ymm6
	vmulpd	.LC4(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LC025(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm10, %ymm10

	/* tau = |b1 - b3| */
	vsubpd	%ymm10, %ymm8, %ymm5
	vandpd	.LCABS(%rip), %ymm5, %ymm5

	/* c_k = 1 + tau/(b_k + 1e-36) */
	vaddpd	.LCEPS(%rip), %ymm8, %ymm6
	vdivpd	%ymm6, %ymm5, %ymm6
	vaddpd	.LCONE(%rip), %ymm6, %ymm8
	vaddpd	.LCEPS(%rip), %ymm9, %ymm12
	vdivpd	%ymm12, %ymm5, %ymm12
	vaddpd	.LCONE(%rip), %ymm12, %ymm9
	vaddpd	.LCEPS(%rip), %ymm10, %ymm13
	vdivpd	%ymm13, %ymm5, %ymm13
	vaddpd	.LCONE(%rip), %ymm13, %ymm10

	/* ---- right face: weights 0.1 c1, 0.6 c2, 0.3 c3 ---- */
	vmulpd	.LC01(%rip), %ymm8, %ymm11
	vmulpd	.LC06(%rip), %ymm9, %ymm12
	vmulpd	.LC03(%rip), %ymm10, %ymm13
	vaddpd	%ymm12, %ymm11, %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmulpd	.LC6(%rip), %ymm14, %ymm14	/* 6*sum(w) */
	/* 2 s0 - 7 s1 + 11 s2 */
	vaddpd	%ymm0, %ymm0, %ymm5
	vmulpd	.LC7(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vmulpd	.LC11(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm11, %ymm11
	/* -s1 + 5 s2 + 2 s3 */
	vmulpd	.LC5(%rip), %ymm2, %ymm5
	vsubpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm3, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm12, %ymm12
	/* 2 s2 + 5 s3 - s4 */
	vaddpd	%ymm2, %ymm2, %ymm5
	vmulpd	.LC5(%rip), %ymm3, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm13, %ymm13
	vaddpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm13, %ymm11, %ymm11
	vdivpd	%ymm14, %ymm11, %ymm15		/* right */

	/* ---- left face: weights 0.3 c1, 0.6 c2, 0.1 c3 ---- */
	vmulpd	.LC03(%rip), %ymm8, %ymm11
	vmulpd	.LC06(%rip), %ymm9, %ymm12
	vmulpd	.LC01(%rip), %ymm10, %ymm13
	vaddpd	%ymm12, %ymm11, %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmulpd	.LC6(%rip), %ymm14, %ymm14	/* 6*sum(v) */
	/* -s0 + 5 s1 + 2 s2 */
	vmulpd	.LC5(%rip), %ymm1, %ymm5
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm11, %ymm11
	/* 2 s1 + 5 s2 - s3 */
	vaddpd	%ymm1, %ymm1, %ymm5
	vmulpd	.LC5(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm12, %ymm12
	/* 11 s2 - 7 s3 + 2 s4 */
	vmulpd	.LC11(%rip), %ymm2, %ymm5
	vmulpd	.LC7(%rip), %ymm3, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm13, %ymm13
	vaddpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm13, %ymm11, %ymm11
	vdivpd	%ymm14, %ymm11, %ymm11		/* left */

	/* flattening: face = f*face + (1-f)*s2 */
	vmovupd	.LCONE(%rip), %ymm6
	vsubpd	%ymm7, %ymm6, %ymm6
	vmulpd	%ymm2, %ymm6, %ymm6		/* (1-f)*s2 */
	vmulpd	%ymm7, %ymm15, %ymm15
	vaddpd	%ymm6, %ymm15, %ymm15
	vmulpd	%ymm7, %ymm11, %ymm11
	vaddpd	%ymm6, %ymm11, %ymm11

	/* if (right-s2)*(s2-left) <= 0 -> both = s2 */
	vsubpd	%ymm2, %ymm15, %ymm5
	vsubpd	%ymm11, %ymm2, %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vcmppd	$0x0e, %ymm6, %ymm5, %ymm5	/* mask = (d > 0) */
	vblendvpd %ymm5, %ymm15, %ymm2, %ymm15
	vblendvpd %ymm5, %ymm11, %ymm2, %ymm11

	vmovupd	%ymm11, \off+0(%rcx)		/* qm: left face  */
	vmovupd	%ymm15, \off+0(%r8)		/* qp: right face */
.endm

	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	.cfi_startproc
	testq	%rdi, %rdi
	jle	.Ldone

	/* keep the floors in the red zone; all 16 ymm regs are in use */
	vmovsd	%xmm0, -8(%rsp)			/* smalldens */
	vmovsd	%xmm1, -16(%rsp)		/* smallpres */

	/* rsi -> q + 7*i (cell i-2, var 0); rdx -> flat+i; rcx -> qm+7*i; r8 -> qp+7*i */
	.p2align 4
.Lloop:
	vbroadcastsd (%rdx), %ymm7		/* flat[i] */

	WGROUP	0				/* variables 0,1,2,3 */
	WGROUP	24				/* variables 3,4,5,6 */

	/* density floor (var 0) and pressure floor (var 4) */
	vmovsd	-8(%rsp), %xmm0
	vmovsd	-16(%rsp), %xmm1
	vmaxsd	0(%rcx), %xmm0, %xmm2
	vmovsd	%xmm2, 0(%rcx)
	vmaxsd	0(%r8), %xmm0, %xmm2
	vmovsd	%xmm2, 0(%r8)
	vmaxsd	32(%rcx), %xmm1, %xmm2
	vmovsd	%xmm2, 32(%rcx)
	vmaxsd	32(%r8), %xmm1, %xmm2
	vmovsd	%xmm2, 32(%r8)

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Ldone:
	ret
	.cfi_endproc
	.size	spark_weno, .-spark_weno

	.section	.note.GNU-stack,"",@progbits
