/* spark_weno.s
 *
 *   void spark_weno(long n, const double *q, const double *flat,
 *                   double smalldens, double smallpres,
 *                   double *qm, double *qp);
 *
 *    rdi = n   rsi = q   rdx = flat
 *    xmm0 = smalldens   xmm1 = smallpres
 *    rcx = qm   r8 = qp
 *
 * Cells -2 .. n+1 live at q + 56*(i+2); exactly 7 doubles per cell:
 *   0: rho, 1: ux, 2: uy, 3: uz, 4: p, 5: gamma, 6: eint
 */

	.text

/* ---------------------------------------------------------------- *
 * WENO_GROUP o
 *   Reconstructs the 4 variables that start at byte offset o (0 or
 *   24) inside the 56-byte cells.  Branches:
 *     \o = 0   -> variables 0..3 (rho, ux, uy, uz)
 *     \o = 24  -> variables 3..6 (uz, p, gamma, e)
 *
 *   A = q_{i-2}, B = q_{i-1}, C = q_i, D = q_{i+1}, E = q_{i+2}
 *
 *   On exit  ymm6 = u+ (right face),  ymm7 = u- (left face).
 * ---------------------------------------------------------------- */

.macro WENO_GROUP o
	/* accumulators MUST start at zero */
	vxorpd	%ymm6, %ymm6, %ymm6		/* 0 (right face sum)	*/
	vxorpd	%ymm7, %ymm7, %ymm7		/* 0 (left  face sum)	*/

	/* ---------------- stencil ---------------- */
	vmovupd	\o(%rsi,%rax), %ymm8		/* A = q_{i-2}		*/
	vmovupd	\o+56(%rsi,%rax), %ymm9		/* B = q_{i-1}		*/
	vmovupd	\o+112(%rsi,%rax), %ymm10	/* C = q_i		*/
	vmovupd	\o+168(%rsi,%rax), %ymm11	/* D = q_{i+1}		*/
	vmovupd	\o+224(%rsi,%rax), %ymm12	/* E = q_{i+2}		*/

	/* ---------------- beta1 ------------------- */
	vaddpd	%ymm9, %ymm9, %ymm1		/* 2B			*/
	vsubpd	%ymm1, %ymm8, %ymm0		/* A - 2B		*/
	vaddpd	%ymm10, %ymm0, %ymm0		/* A - 2B + C		*/
	vmulpd	%ymm0, %ymm0, %ymm0
	vmulpd	.LC1312(%rip), %ymm0, %ymm0	/* 13/12 x^2		*/
	vmulpd	.LC4(%rip), %ymm9, %ymm1	/* 4B			*/
	vsubpd	%ymm1, %ymm8, %ymm1		/* A - 4B		*/
	vmulpd	.LC3(%rip), %ymm10, %ymm2	/* 3C			*/
	vaddpd	%ymm2, %ymm1, %ymm1		/* A - 4B + 3C		*/
	vmulpd	%ymm1, %ymm1, %ymm1
	vmulpd	.LC14(%rip), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0		/* beta1		*/

	/* ---------------- beta2 ------------------- */
	vaddpd	%ymm10, %ymm10, %ymm1		/* 2C			*/
	vsubpd	%ymm1, %ymm9, %ymm1		/* B - 2C		*/
	vaddpd	%ymm11, %ymm1, %ymm1		/* B - 2C + D		*/
	vmulpd	%ymm1, %ymm1, %ymm1
	vmulpd	.LC1312(%rip), %ymm1, %ymm1
	vsubpd	%ymm11, %ymm9, %ymm2		/* B - D		*/
	vmulpd	%ymm2, %ymm2, %ymm2
	vmulpd	.LC14(%rip), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1		/* beta2		*/

	/* ---------------- beta3 ------------------- */
	vaddpd	%ymm11, %ymm11, %ymm2		/* 2D			*/
	vsubpd	%ymm2, %ymm10, %ymm2		/* C - 2D		*/
	vaddpd	%ymm12, %ymm2, %ymm2		/* C - 2D + E		*/
	vmulpd	%ymm2, %ymm2, %ymm2
	vmulpd	.LC1312(%rip), %ymm2, %ymm2
	vmulpd	.LC3(%rip), %ymm10, %ymm3	/* 3C			*/
	vmulpd	.LC4(%rip), %ymm11, %ymm4	/* 4D			*/
	vsubpd	%ymm4, %ymm3, %ymm3		/* 3C - 4D		*/
	vaddpd	%ymm12, %ymm3, %ymm3		/* 3C - 4D + E		*/
	vmulpd	%ymm3, %ymm3, %ymm3
	vmulpd	.LC14(%rip), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2		/* beta3		*/

	/* ---------------- tau5, t_k = 1 + tau/(beta+eps) -------- */
	vsubpd	%ymm2, %ymm0, %ymm3		/* beta1 - beta3	*/
	vandpd	.LCabs(%rip), %ymm3, %ymm3	/* tau5			*/
	vaddpd	.LCeps(%rip), %ymm0, %ymm4
	vdivpd	%ymm4, %ymm3, %ymm13
	vaddpd	.LC1(%rip), %ymm13, %ymm13	/* t1			*/
	vaddpd	.LCeps(%rip), %ymm1, %ymm4
	vdivpd	%ymm4, %ymm3, %ymm14
	vaddpd	.LC1(%rip), %ymm14, %ymm14	/* t2			*/
	vaddpd	.LCeps(%rip), %ymm2, %ymm4
	vdivpd	%ymm4, %ymm3, %ymm15
	vaddpd	.LC1(%rip), %ymm15, %ymm15	/* t3			*/

	/* ---------------- alpha sums S+ , S- --------------------- */
	vmulpd	.LCg010(%rip), %ymm13, %ymm4	/* 0.1 t1		*/
	vmulpd	.LCg060(%rip), %ymm14, %ymm0	/* 0.6 t2		*/
	vaddpd	%ymm0, %ymm4, %ymm4
	vmulpd	.LCg030(%rip), %ymm15, %ymm0	/* 0.3 t3		*/
	vaddpd	%ymm0, %ymm4, %ymm4		/* S+			*/
	vmulpd	.LCg030(%rip), %ymm13, %ymm5	/* 0.3 t1		*/
	vmulpd	.LCg060(%rip), %ymm14, %ymm0
	vaddpd	%ymm0, %ymm5, %ymm5
	vmulpd	.LCg010(%rip), %ymm15, %ymm0
	vaddpd	%ymm0, %ymm5, %ymm5		/* S-			*/

	/* ---------------- k = 1 : (A,B,C) ------------------------ */
	vmulpd	.LC13(%rip), %ymm8, %ymm0	/* A/3			*/
	vmulpd	.LC76(%rip), %ymm9, %ymm1	/* 7B/6			*/
	vsubpd	%ymm1, %ymm0, %ymm0
	vmulpd	.LC116(%rip), %ymm10, %ymm1	/* 11C/6		*/
	vaddpd	%ymm1, %ymm0, %ymm0		/* P1			*/
	vmulpd	.LC56(%rip), %ymm9, %ymm1	/* 5B/6			*/
	vmulpd	.LC16(%rip), %ymm8, %ymm2	/* A/6			*/
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	.LC13(%rip), %ymm10, %ymm2	/* C/3			*/
	vaddpd	%ymm2, %ymm1, %ymm1		/* M1			*/
	vmulpd	.LCg010(%rip), %ymm13, %ymm2	/* 0.1 t1		*/
	vdivpd	%ymm4, %ymm2, %ymm2		/* omega+_1		*/
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm6, %ymm6
	vmulpd	.LCg030(%rip), %ymm13, %ymm3	/* 0.3 t1		*/
	vdivpd	%ymm5, %ymm3, %ymm3		/* omega-_1		*/
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm7, %ymm7

	/* ---------------- k = 2 : (B,C,D) ------------------------ */
	vmulpd	.LC56(%rip), %ymm10, %ymm0	/* 5C/6			*/
	vmulpd	.LC16(%rip), %ymm9, %ymm1	/* B/6			*/
	vsubpd	%ymm1, %ymm0, %ymm0
	vmulpd	.LC13(%rip), %ymm11, %ymm1	/* D/3			*/
	vaddpd	%ymm1, %ymm0, %ymm0		/* P2			*/
	vmulpd	.LC13(%rip), %ymm9, %ymm1	/* B/3			*/
	vmulpd	.LC56(%rip), %ymm10, %ymm2	/* 5C/6			*/
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	.LC16(%rip), %ymm11, %ymm2	/* D/6			*/
	vsubpd	%ymm2, %ymm1, %ymm1		/* M2			*/
	vmulpd	.LCg060(%rip), %ymm14, %ymm2	/* 0.6 t2		*/
	vdivpd	%ymm4, %ymm2, %ymm2		/* omega+_2		*/
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm6, %ymm6
	vmulpd	.LCg060(%rip), %ymm14, %ymm3	/* 0.6 t2		*/
	vdivpd	%ymm5, %ymm3, %ymm3		/* omega-_2		*/
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm7, %ymm7

	/* ---------------- k = 3 : (C,D,E) ------------------------ */
	vmulpd	.LC13(%rip), %ymm10, %ymm0	/* C/3			*/
	vmulpd	.LC56(%rip), %ymm11, %ymm1	/* 5D/6			*/
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	.LC16(%rip), %ymm12, %ymm1	/* E/6			*/
	vsubpd	%ymm1, %ymm0, %ymm0		/* P3			*/
	vmulpd	.LC116(%rip), %ymm10, %ymm1	/* 11C/6		*/
	vmulpd	.LC76(%rip), %ymm11, %ymm2	/* 7D/6			*/
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	.LC13(%rip), %ymm12, %ymm2	/* E/3			*/
	vaddpd	%ymm2, %ymm1, %ymm1		/* M3			*/
	vmulpd	.LCg030(%rip), %ymm15, %ymm2	/* 0.3 t3		*/
	vdivpd	%ymm4, %ymm2, %ymm2		/* omega+_3		*/
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm6, %ymm6
	vmulpd	.LCg010(%rip), %ymm15, %ymm3	/* 0.1 t3		*/
	vdivpd	%ymm5, %ymm3, %ymm3		/* omega-_3		*/
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm7, %ymm7

	/* ---------------- blend with flatness --------------------- */
	vbroadcastsd (%rdx), %ymm2		/* f			*/
	vmovupd	.LC1(%rip), %ymm0
	vsubpd	%ymm2, %ymm0, %ymm0		/* 1 - f		*/
	vmulpd	%ymm2, %ymm6, %ymm6		/* f * u+		*/
	vmulpd	%ymm2, %ymm7, %ymm7		/* f * u-		*/
	vmulpd	%ymm0, %ymm10, %ymm0		/* (1 - f) * q_i	*/
	vaddpd	%ymm0, %ymm6, %ymm6
	vaddpd	%ymm0, %ymm7, %ymm7

	/* ------------- monotonicity plateau ---------------------- */
	vsubpd	%ymm10, %ymm6, %ymm0		/* u+ - q_i		*/
	vsubpd	%ymm7, %ymm10, %ymm1		/* q_i - u-		*/
	vmulpd	%ymm1, %ymm0, %ymm0		/* product		*/
	vxorpd	%ymm2, %ymm2, %ymm2		/* 0			*/
	vcmppd	$2, %ymm2, %ymm0, %ymm1		/* mask = product <= 0	*/
	vxorpd	.LCones(%rip), %ymm1, %ymm2	/* ~mask		*/
	vandpd	%ymm1, %ymm10, %ymm3		/* q_i & mask		*/
	vandpd	%ymm2, %ymm6, %ymm6
	vandpd	%ymm2, %ymm7, %ymm7
	vpor	%ymm3, %ymm6, %ymm6		/* u+			*/
	vpor	%ymm3, %ymm7, %ymm7		/* u-			*/
.endm

/* ---------------------------------------------------------------- */

	.globl	spark_weno
	.p2align 4
	.type	spark_weno, @function
spark_weno:
	testq	%rdi, %rdi
	jle	.Ldone

	/*
	 * Keep smalldens/smallpres in memory: the reconstruction uses
	 * every vector register, so they must not be kept in a register
	 * that the WENO_GROUP macro clobbers.
	 */
	subq	$32, %rsp
	vmovsd	%xmm0, (%rsp)			/* smalldens		*/
	vmovsd	%xmm1, 8(%rsp)			/* smallpres		*/

	xorl	%eax, %eax			/* 56 * i		*/

	.p2align 4
.Lcell:
	/* ---- variables 0..3 ---------------------------------- */
	WENO_GROUP 0
	vmovupd	%ymm7, (%rcx,%rax)		/* qm = u-		*/
	vmovupd	%ymm6, (%r8,%rax)		/* qp = u+		*/

	/* ---- variables 3..6 ---------------------------------- */
	WENO_GROUP 24
	vmovupd	%ymm7, 24(%rcx,%rax)		/* qm (var 3 overlaps)	*/
	vmovupd	%ymm6, 24(%r8,%rax)		/* qp (var 3 overlaps)	*/

	/* ---- density and pressure floors ---------------------- */
	vmovsd	(%rcx,%rax), %xmm0
	vmaxsd	(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)		/* qm rho		*/
	vmovsd	32(%rcx,%rax), %xmm0
	vmaxsd	8(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 32(%rcx,%rax)		/* qm p			*/
	vmovsd	(%r8,%rax), %xmm0
	vmaxsd	(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax)		/* qp rho		*/
	vmovsd	32(%r8,%rax), %xmm0
	vmaxsd	8(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r8,%rax)		/* qp p			*/

	addq	$56, %rax
	addq	$8, %rdx
	decq	%rdi
	jg	.Lcell

	addq	$32, %rsp

.Ldone:
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

/* ---------------------------------------------------------------- */

	.section .rodata

	.balign 32
.LC13:
	.rept 4
	.double	0.3333333333333333333333333333333333	/* 1/3	*/
	.endr

	.balign 32
.LC16:
	.rept 4
	.double	0.1666666666666666666666666666666667	/* 1/6	*/
	.endr

	.balign 32
.LC56:
	.rept 4
	.double	0.8333333333333333333333333333333333	/* 5/6	*/
	.endr

	.balign 32
.LC76:
	.rept 4
	.double	1.1666666666666666666666666666666667	/* 7/6	*/
	.endr

	.balign 32
.LC116:
	.rept 4
	.double	1.8333333333333333333333333333333333	/* 11/6 */
	.endr

	.balign 32
.LC1312:
	.rept 4
	.double	1.0833333333333333333333333333333333	/* 13/12 */
	.endr

	.balign 32
.LC14:
	.rept 4
	.double	0.25				/* 1/4	*/
	.endr

	.balign 32
.LC3:
	.rept 4
	.double	3.0
	.endr

	.balign 32
.LC4:
	.rept 4
	.double	4.0
	.endr

	.balign 32
.LC1:
	.rept 4
	.double	1.0
	.endr

	.balign 32
.LCeps:
	.rept 4
	.double	1e-36
	.endr

	.balign 32
.LCg010:
	.rept 4
	.double	0.1		/* gamma^+_1 = gamma^-_3 */
	.endr

	.balign 32
.LCg030:
	.rept 4
	.double	0.3		/* gamma^+_3 = gamma^-_1 */
	.endr

	.balign 32
.LCg060:
	.rept 4
	.double	0.6		/* gamma^+_2 = gamma^-_2 */
	.endr

	.balign 32
.LCabs:
	.rept 4
	.quad	0x7fffffffffffffff	/* |x| mask */
	.endr

	.balign 32
.LCones:
	.rept 4
	.quad	0xffffffffffffffff	/* all ones  */
	.endr

	.section .note.GNU-stack,"",@progbits
