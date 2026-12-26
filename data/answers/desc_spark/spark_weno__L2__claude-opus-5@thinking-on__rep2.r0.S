/* spark_weno: WENO-Z reconstruction, 7 variables per cell.
 *
 *   void spark_weno(long n, const double *q, const double *flat,
 *                   double smalldens, double smallpres,
 *                   double *qm, double *qp);
 *
 *   rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp,
 *   xmm0 = smalldens, xmm1 = smallpres
 *
 * The 7 variables of a cell are handled with two 4-wide AVX passes:
 * lanes v=0..3 and lanes v=3..6 (variable 3 is simply computed twice).
 * Stack: 0..31 = [smalldens,-inf,-inf,-inf], 32..63 = [-inf,smallpres,-inf,-inf],
 *        64..95 = (1-f)*q_i of the current pass.
 */

	.section .rodata
	.align 32
c1_3:	.quad 0x3FD5555555555555, 0x3FD5555555555555
	.quad 0x3FD5555555555555, 0x3FD5555555555555
	.align 32
c1_6:	.quad 0x3FC5555555555555, 0x3FC5555555555555
	.quad 0x3FC5555555555555, 0x3FC5555555555555
	.align 32
c5_6:	.quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
	.quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
	.align 32
c7_6:	.quad 0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
	.quad 0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
	.align 32
c11_6:	.quad 0x3FFD555555555555, 0x3FFD555555555555
	.quad 0x3FFD555555555555, 0x3FFD555555555555
	.align 32
c13_12:	.quad 0x3FF1555555555555, 0x3FF1555555555555
	.quad 0x3FF1555555555555, 0x3FF1555555555555
	.align 32
c1_4:	.quad 0x3FD0000000000000, 0x3FD0000000000000
	.quad 0x3FD0000000000000, 0x3FD0000000000000
	.align 32
c3:	.quad 0x4008000000000000, 0x4008000000000000
	.quad 0x4008000000000000, 0x4008000000000000
	.align 32
c4:	.quad 0x4010000000000000, 0x4010000000000000
	.quad 0x4010000000000000, 0x4010000000000000
	.align 32
c01:	.quad 0x3FB999999999999A, 0x3FB999999999999A
	.quad 0x3FB999999999999A, 0x3FB999999999999A
	.align 32
c06:	.quad 0x3FE3333333333333, 0x3FE3333333333333
	.quad 0x3FE3333333333333, 0x3FE3333333333333
	.align 32
c03:	.quad 0x3FD3333333333333, 0x3FD3333333333333
	.quad 0x3FD3333333333333, 0x3FD3333333333333
	.align 32
cone:	.quad 0x3FF0000000000000, 0x3FF0000000000000
	.quad 0x3FF0000000000000, 0x3FF0000000000000
	.align 32
ceps:	.double 1e-36, 1e-36, 1e-36, 1e-36
	.align 32
cabs:	.quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.align 32
cninf:	.quad 0xFFF0000000000000, 0xFFF0000000000000
	.quad 0xFFF0000000000000, 0xFFF0000000000000

	.text

/* one 4-lane pass; \off = byte offset of first variable (0 or 24),
 * \bnd = stack offset of the floor vector (0 or 32).
 * %rsi points at q + 56*i, %rcx at qm + 56*i, %r8 at qp + 56*i,
 * %ymm15 holds flat[i] broadcast.  Uses %ymm0-%ymm14.
 */
.macro WPASS off, bnd
	/* a=q_{i-2} b=q_{i-1} c=q_i d=q_{i+1} e=q_{i+2} */
	vmovupd	\off+0(%rsi), %ymm0
	vmovupd	\off+56(%rsi), %ymm1
	vmovupd	\off+112(%rsi), %ymm2
	vmovupd	\off+168(%rsi), %ymm3
	vmovupd	\off+224(%rsi), %ymm4

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	vaddpd	%ymm1, %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	c4(%rip), %ymm1, %ymm12
	vsubpd	%ymm12, %ymm0, %ymm12
	vmulpd	c3(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm12, %ymm12, %ymm12
	vmulpd	c13_12(%rip), %ymm5, %ymm5
	vmulpd	c1_4(%rip), %ymm12, %ymm12
	vaddpd	%ymm12, %ymm5, %ymm5

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	vaddpd	%ymm2, %ymm2, %ymm6
	vsubpd	%ymm6, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm6
	vsubpd	%ymm3, %ymm1, %ymm12
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm12, %ymm12, %ymm12
	vmulpd	c13_12(%rip), %ymm6, %ymm6
	vmulpd	c1_4(%rip), %ymm12, %ymm12
	vaddpd	%ymm12, %ymm6, %ymm6

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	vaddpd	%ymm3, %ymm3, %ymm7
	vsubpd	%ymm7, %ymm2, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7
	vmulpd	c3(%rip), %ymm2, %ymm12
	vmulpd	c4(%rip), %ymm3, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vaddpd	%ymm4, %ymm12, %ymm12
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	%ymm12, %ymm12, %ymm12
	vmulpd	c13_12(%rip), %ymm7, %ymm7
	vmulpd	c1_4(%rip), %ymm12, %ymm12
	vaddpd	%ymm12, %ymm7, %ymm7

	/* tau5 = |beta1-beta3| */
	vsubpd	%ymm7, %ymm5, %ymm11
	vandpd	cabs(%rip), %ymm11, %ymm11

	/* t_k = 1 + tau5/(beta_k+eps) */
	vmovapd	ceps(%rip), %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5
	vaddpd	%ymm13, %ymm6, %ymm6
	vaddpd	%ymm13, %ymm7, %ymm7
	vdivpd	%ymm5, %ymm11, %ymm5
	vdivpd	%ymm6, %ymm11, %ymm6
	vdivpd	%ymm7, %ymm11, %ymm7
	vmovapd	cone(%rip), %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5
	vaddpd	%ymm13, %ymm6, %ymm6
	vaddpd	%ymm13, %ymm7, %ymm7

	/* (1-f)*c */
	vsubpd	%ymm15, %ymm13, %ymm14
	vmulpd	%ymm2, %ymm14, %ymm14
	vmovapd	%ymm14, 64(%rsp)

	/* omega+ = (0.1 t1, 0.6 t2, 0.3 t3)/sum */
	vmulpd	c01(%rip), %ymm5, %ymm8
	vmulpd	c06(%rip), %ymm6, %ymm9
	vmulpd	c03(%rip), %ymm7, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm13, %ymm11
	vmulpd	%ymm11, %ymm8, %ymm8
	vmulpd	%ymm11, %ymm9, %ymm9
	vmulpd	%ymm11, %ymm10, %ymm10

	/* P1 = 1/3 a - 7/6 b + 11/6 c */
	vmulpd	c1_3(%rip), %ymm0, %ymm12
	vmulpd	c7_6(%rip), %ymm1, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	c11_6(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm8, %ymm12, %ymm14
	/* P2 = 5/6 c - 1/6 b + 1/3 d */
	vmulpd	c5_6(%rip), %ymm2, %ymm12
	vmulpd	c1_6(%rip), %ymm1, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	c1_3(%rip), %ymm3, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm9, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm14, %ymm14
	/* P3 = 1/3 c + 5/6 d - 1/6 e */
	vmulpd	c1_3(%rip), %ymm2, %ymm12
	vmulpd	c5_6(%rip), %ymm3, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	c1_6(%rip), %ymm4, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm14, %ymm14
	/* u+ = f*sum + (1-f)*c */
	vmulpd	%ymm15, %ymm14, %ymm14
	vaddpd	64(%rsp), %ymm14, %ymm14

	/* omega- = (0.3 t1, 0.6 t2, 0.1 t3)/sum */
	vmulpd	c03(%rip), %ymm5, %ymm8
	vmulpd	c06(%rip), %ymm6, %ymm9
	vmulpd	c01(%rip), %ymm7, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vmovapd	cone(%rip), %ymm13
	vdivpd	%ymm11, %ymm13, %ymm11
	vmulpd	%ymm11, %ymm8, %ymm8
	vmulpd	%ymm11, %ymm9, %ymm9
	vmulpd	%ymm11, %ymm10, %ymm10

	/* M1 = 5/6 b - 1/6 a + 1/3 c */
	vmulpd	c5_6(%rip), %ymm1, %ymm12
	vmulpd	c1_6(%rip), %ymm0, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	c1_3(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm8, %ymm12, %ymm5
	/* M2 = 1/3 b + 5/6 c - 1/6 d */
	vmulpd	c1_3(%rip), %ymm1, %ymm12
	vmulpd	c5_6(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	c1_6(%rip), %ymm3, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm9, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm5, %ymm5
	/* M3 = 11/6 c - 7/6 d + 1/3 e */
	vmulpd	c11_6(%rip), %ymm2, %ymm12
	vmulpd	c7_6(%rip), %ymm3, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	c1_3(%rip), %ymm4, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm5, %ymm5
	/* u- = f*sum + (1-f)*c */
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	64(%rsp), %ymm5, %ymm5

	/* monotonicity check: keep only if (u+-c)(c-u-) > 0 */
	vsubpd	%ymm2, %ymm14, %ymm11
	vsubpd	%ymm5, %ymm2, %ymm12
	vmulpd	%ymm12, %ymm11, %ymm11
	vxorpd	%ymm13, %ymm13, %ymm13
	vcmppd	$0x1e, %ymm13, %ymm11, %ymm11
	vblendvpd %ymm11, %ymm14, %ymm2, %ymm14
	vblendvpd %ymm11, %ymm5, %ymm2, %ymm5

	/* floors for density / pressure lanes */
	vmaxpd	\bnd(%rsp), %ymm14, %ymm14
	vmaxpd	\bnd(%rsp), %ymm5, %ymm5

	vmovupd	%ymm14, \off(%r8)
	vmovupd	%ymm5, \off(%rcx)
.endm

	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	pushq	%rbp
	movq	%rsp, %rbp
	andq	$-32, %rsp
	subq	$128, %rsp

	/* build the per-lane floor vectors */
	vmovapd	cninf(%rip), %ymm2
	vmovapd	%ymm2, 0(%rsp)
	vmovapd	%ymm2, 32(%rsp)
	vmovsd	%xmm0, 0(%rsp)			/* lane 0 of pass 1 -> density */
	vmovsd	%xmm1, 40(%rsp)			/* lane 1 of pass 2 -> pressure */

.Lloop:
	vbroadcastsd (%rdx), %ymm15
	WPASS	0, 0
	WPASS	24, 32

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jnz	.Lloop

	vzeroupper
	movq	%rbp, %rsp
	popq	%rbp
.Lret:
	ret
	.size	spark_weno, .-spark_weno
	.section	.note.GNU-stack,"",@progbits
