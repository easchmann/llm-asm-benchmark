/* spark_weno:  WENO-Z face reconstruction of a 7-variable primitive state
 *
 *   void spark_weno(long n, const double *q, const double *flat,
 *                   double smalldens, double smallpres,
 *                   double *qm, double *qp);
 *
 * Cell i (0 <= i < n) lives at q + 56*i + 56*2  (7 doubles: rho,ux,uy,uz,p,g,e)
 * i.e. value v of cell j is at q[7*(j+2)+v].
 */

	.text

/* ------------------------------------------------------------------ */
/* Compute the reconstruction of one 4-variable group of one cell.
 *
 *   \o   : byte offset of the group inside a cell (0 or 16)
 *
 * Uses (preserved across the whole expansion):
 *   ymm13,ymm14,ymm15  ->  t1,t2,t3
 *   ymm8..12           ->  q_{i-2}..q_{i+2} (A,B,C,D,E)
 * On exit:
 *   ymm3 = u+   (right face), ymm4 = u-   (left face)
 */
.macro WENO_GROUP o
	/* ---- cell values of the five-point stencil ------------------- */
	vmovupd	\o+0(%rsi,%rax), %ymm8		/* A = q_{i-2} */
	vmovupd	\o+56(%rsi,%rax), %ymm9		/* B = q_{i-1} */
	vmovupd	\o+112(%rsi,%rax), %ymm10	/* C = q_i     */
	vmovupd	\o+168(%rsi,%rax), %ymm11	/* D = q_{i+1} */
	vmovupd	\o+224(%rsi,%rax), %ymm12	/* E = q_{i+2} */

	/* ---- beta1 = 13/12 (A-2B+C)^2 + 1/4 (A-4B+3C)^2 -------------- */
	vaddpd	%ymm10, %ymm8, %ymm0		/* A + C		 */
	vaddpd	%ymm9, %ymm9, %ymm1		/* 2B		 */
	vsubpd	%ymm1, %ymm0, %ymm0		/* A - 2B + C	 */
	vmulpd	%ymm0, %ymm0, %ymm0
	vmulpd	.LC1312(%rip), %ymm0, %ymm0
	vmulpd	.LC3(%rip), %ymm10, %ymm1	/* 3C		 */
	vmulpd	.LC4(%rip), %ymm9, %ymm2	/* 4B		 */
	vsubpd	%ymm2, %ymm1, %ymm1		/* 3C - 4B	 */
	vaddpd	%ymm8, %ymm1, %ymm1		/* A - 4B + 3C	 */
	vmulpd	%ymm1, %ymm1, %ymm1
	vmulpd	.LC14(%rip), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm13		/* beta1	 */

	/* ---- beta2 = 13/12 (B-2C+D)^2 + 1/4 (B-D)^2 ----------------- */
	vaddpd	%ymm11, %ymm9, %ymm0		/* B + D		 */
	vaddpd	%ymm10, %ymm10, %ymm1		/* 2C		 */
	vsubpd	%ymm1, %ymm0, %ymm0		/* B - 2C + D	 */
	vmulpd	%ymm0, %ymm0, %ymm0
	vmulpd	.LC1312(%rip), %ymm0, %ymm0
	vsubpd	%ymm11, %ymm9, %ymm1		/* B - D		 */
	vmulpd	%ymm1, %ymm1, %ymm1
	vmulpd	.LC14(%rip), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm14		/* beta2	 */

	/* ---- beta3 = 13/12 (C-2D+E)^2 + 1/4 (3C-4D+E)^2 ------------- */
	vaddpd	%ymm12, %ymm10, %ymm0		/* C + E		 */
	vaddpd	%ymm11, %ymm11, %ymm1		/* 2D		 */
	vsubpd	%ymm1, %ymm0, %ymm0		/* C - 2D + E	 */
	vmulpd	%ymm0, %ymm0, %ymm0
	vmulpd	.LC1312(%rip), %ymm0, %ymm0
	vmulpd	.LC3(%rip), %ymm10, %ymm1	/* 3C		 */
	vmulpd	.LC4(%rip), %ymm11, %ymm2	/* 4D		 */
	vsubpd	%ymm2, %ymm1, %ymm1		/* 3C - 4D	 */
	vaddpd	%ymm12, %ymm1, %ymm1		/* 3C - 4D + E	 */
	vmulpd	%ymm1, %ymm1, %ymm1
	vmulpd	.LC14(%rip), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm15		/* beta3	 */

	/* ---- tau5 = |beta1 - beta3|, t_k = 1 + tau5/(beta_k+eps) ----- */
	vsubpd	%ymm15, %ymm13, %ymm0		/* beta1 - beta3	 */
	vandpd	.LCabs(%rip), %ymm0, %ymm0	/* tau5		 */
	vaddpd	.LCeps(%rip), %ymm13, %ymm1
	vdivpd	%ymm1, %ymm0, %ymm1		/* tau5/(beta1+eps)	 */
	vaddpd	.LC1(%rip), %ymm1, %ymm13	/* t1			 */
	vaddpd	.LCeps(%rip), %ymm14, %ymm1
	vdivpd	%ymm1, %ymm0, %ymm1
	vaddpd	.LC1(%rip), %ymm1, %ymm14	/* t2			 */
	vaddpd	.LCeps(%rip), %ymm15, %ymm1
	vdivpd	%ymm1, %ymm0, %ymm1
	vaddpd	.LC1(%rip), %ymm1, %ymm15	/* t3			 */

	/* ---- accumulators:  AccP, AccM, S+, S- ---------------------- */
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6

	/* ---- k = 1 : stencil (A,B,C), gamma+ = 0.1, gamma- = 0.3 ----- */
	vmulpd	.LC13(%rip), %ymm8, %ymm0	/* A/3		 */
	vmulpd	.LC76(%rip), %ymm9, %ymm1	/* 7B/6		 */
	vsubpd	%ymm1, %ymm0, %ymm0
	vmulpd	.LC116(%rip), %ymm10, %ymm1	/* 11C/6	 */
	vaddpd	%ymm1, %ymm0, %ymm0		/* P1		 */
	vmulpd	.LC56(%rip), %ymm9, %ymm1	/* 5B/6		 */
	vmulpd	.LC16(%rip), %ymm8, %ymm2	/* A/6		 */
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	.LC13(%rip), %ymm10, %ymm2	/* C/3		 */
	vaddpd	%ymm2, %ymm1, %ymm1		/* M1		 */
	vmulpd	.LCg010(%rip), %ymm13, %ymm2	/* 0.1*t1	 */
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3		/* AccP +=	 */
	vaddpd	%ymm2, %ymm5, %ymm5		/* S+  +=	 */
	vmulpd	.LCg030(%rip), %ymm13, %ymm2	/* 0.3*t1	 */
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4		/* AccM +=	 */
	vaddpd	%ymm2, %ymm6, %ymm6		/* S-  +=	 */

	/* ---- k = 2 : stencil (B,C,D), gamma+ = gamma- = 0.6 ---------- */
	vmulpd	.LC56(%rip), %ymm10, %ymm0	/* 5C/6		 */
	vmulpd	.LC16(%rip), %ymm9, %ymm1	/* B/6		 */
	vsubpd	%ymm1, %ymm0, %ymm0
	vmulpd	.LC13(%rip), %ymm11, %ymm1	/* D/3		 */
	vaddpd	%ymm1, %ymm0, %ymm0		/* P2		 */
	vmulpd	.LC13(%rip), %ymm9, %ymm1	/* B/3		 */
	vmulpd	.LC16(%rip), %ymm11, %ymm2	/* D/6		 */
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	.LC56(%rip), %ymm10, %ymm2	/* 5C/6		 */
	vaddpd	%ymm2, %ymm1, %ymm1		/* M2		 */
	vmulpd	.LCg060(%rip), %ymm14, %ymm2	/* 0.6*t2	 */
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm2, %ymm1, %ymm1		/* same weight	 */
	vaddpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm6, %ymm6

	/* ---- k = 3 : stencil (C,D,E), gamma+ = 0.3, gamma- = 0.1 ----- */
	vmulpd	.LC13(%rip), %ymm10, %ymm0	/* C/3		 */
	vmulpd	.LC56(%rip), %ymm11, %ymm1	/* 5D/6		 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	.LC16(%rip), %ymm12, %ymm1	/* E/6		 */
	vsubpd	%ymm1, %ymm0, %ymm0		/* P3		 */
	vmulpd	.LC116(%rip), %ymm10, %ymm1	/* 11C/6	 */
	vmulpd	.LC76(%rip), %ymm11, %ymm2	/* 7D/6		 */
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	.LC13(%rip), %ymm12, %ymm2	/* E/3		 */
	vaddpd	%ymm2, %ymm1, %ymm1		/* M3		 */
	vmulpd	.LCg030(%rip), %ymm15, %ymm2	/* 0.3*t3	 */
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	.LCg010(%rip), %ymm15, %ymm2	/* 0.1*t3	 */
	vul_:	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm6, %ymm6

	/* ---- u+ = f * (AccP/S+) + (1-f) q_i ,  likewise u- ----------- */
	vdivpd	%ymm5, %ymm3, %ymm3		/* AccP/S+	 */
	vdivpd	%ymm6, %ymm4, %ymm4		/* AccM/S-	 */
	vbroadcastsd (%rdx), %ymm2		/* f		 */
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vsubpd	%ymm2, .LC1(%rip), %ymm1	/* 1 - f	 */
	vmulpd	%ymm1, %ymm10, %ymm1		/* (1-f)*q_i	 */
	vaddpd	%ymm1, %ymm3, %ymm3		/* u+		 */
	vaddpd	%ymm1, %ymm4, %ymm4		/* u-		 */

	/* ---- monotonicity reset: (u+ - q)(q - u-) <= 0 ? q : (u+,u-) - */
	vsubpd	%ymm10, %ymm3, %ymm0		/* u+ - q	 */
	vsubpd	%ymm4, %ymm10, %ymm1		/* q - u-	 */
	vmulpd	%ymm1, %ymm0, %ymm0		/* product	 */
	vxorpd	%ymm1, %ymm1, %ymm1		/* 0		 */
	vcmppd	$18, %ymm1, %ymm0, %ymm1	/* mask = prod <= 0	 */
	vxorpd	.LCones(%rip), %ymm1, %ymm5	/* ~mask		 */
	vandpd	%ymm1, %ymm10, %ymm2		/* q  &  mask		 */
	vandpd	%ymm5, %ymm3, %ymm3		/* u+ & ~mask		 */
	vpor	%ymm2, %ymm3, %ymm3		/* u+			 */
	vandpd	%ymm5, %ymm4, %ymm4		/* u- & ~mask		 */
	vpor	%ymm2, %ymm4, %ymm4		/* u-			 */
.endm

/* ------------------------------------------------------------------ */
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	movq	%xmm0, %r10			/* smalldens	*/
	movq	%xmm1, %r11			/* smallpres	*/

	testq	%rdi, %rdi
	jle	.Lclamps

	xorq	%rax, %rax			/* 56*i			*/
	xorq	%r9, %r9			/* i			*/

	.p2align 4
.Lcell:
	/* ---- variables 0..3 ------------------------------------- */
	WENO_GROUP 0
	vmovupd	%ymm4, (%rcx,%rax)		/* qm = u-		*/
	vmovupd	%ymm3, (%r8,%rax)		/* qp = u+		*/

	/* ---- variables 3..6 (lane 0 = var 3 is not stored) ------- */
	WENO_GROUP 16
	vmovhpd	%xmm4, 32(%rcx,%rax)		/* qm var 4 (p)		*/
	vextractf128 $1, %ymm4, %xmm0
	vmovsd	%xmm0, 40(%rcx,%rax)		/* qm var 5		*/
	vmovhpd	%xmm0, 48(%rcx,%rax)		/* qm var 6		*/
	vmovhpd	%xmm3, 32(%r8,%rax)		/* qp var 4 (p)		*/
	vextractf128 $1, %ymm3, %xmm0
	vmovsd	%xmm0, 40(%r8,%rax)		/* qp var 5		*/
	vmovhpd	%xmm0, 48(%r8,%rax)		/* qp var 6		*/

	addq	$8, %rdx			/* next flatness	*/
	addq	$56, %rax			/* next cell		*/
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lcell

	/* ---- floor the density and pressure of both states ------- */
.Lclamps:
	testq	%rdi, %rdi
	jle	.Lout
	movq	%r10, %xmm8			/* smalldens		*/
	movq	%r11, %xmm9			/* smallpres		*/
	xorq	%rax, %rax
	xorq	%r9, %r9
	.p2align 4
.Lclamploop:
	movsd	(%rcx,%rax), %xmm0
	maxsd	%xmm8, %xmm0
	movsd	%xmm0, (%rcx,%rax)		/* qm rho		*/
	movsd	32(%rcx,%rax), %xmm0
	maxsd	%xmm9, %xmm0
	movsd	%xmm0, 32(%rcx,%rax)		/* qm p			*/
	movsd	(%r8,%rax), %xmm0
	maxsd	%xmm8, %xmm0
	movsd	%xmm0, (%r8,%rax)		/* qp rho		*/
	movsd	32(%r8,%rax), %xmm0
	maxsd	%xmm9, %xmm0
	movsd	%xmm0, 32(%r8,%rax)		/* qp p			*/
	addq	$56, %rax
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lclamploop

.Lout:
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

/* ------------------------------------------------------------------ */
	.section .rodata

#define C4(x)	.rept 4 ; .double x ; .endr

	.balign 32
.LC13:	C4(0.333333333333333333333)	/* 1/3		*/
	.balign 32
.LC56:	C4(0.833333333333333333333)	/* 5/6		*/
	.balign 32
.LC76:	C4(1.16666666666666666667)	/* 7/6		*/
	.balign 32
.LC116:	C4(1.83333333333333333333)	/* 11/6		*/
	.balign 32
.LC16:	C4(0.166666666666666666667)	/* 1/6		*/
	.balign 32
.LC1312: C4(1.08333333333333333333)	/* 13/12	*/
	.balign 32
.LC14:	C4(0.25)			/* 1/4		*/
	.balign 32
.LC3:	C4(3.0)
	.balign 32
.LC4:	C4(4.0)
	.balign 32
.LC1:	C4(1.0)
	.balign 32
.LCeps:	C4(1e-36)
	.balign 32
.LCg010: C4(0.1)			/* gamma^+_1 = gamma^-_3 */
	.balign 32
.LCg030: C4(0.3)			/* gamma^+_3 = gamma^-_1 */
	.balign 32
.LCg060: C4(0.6)			/* gamma^+_2 = gamma^-_2 */
	.balign 32
.LCabs:	.rept 4
	.quad	0x7fffffffffffffff		/* sign bit clear	*/
	.endr
	.balign 32
.LCones: .rept 4
	.quad	0xffffffffffffffff		/* all ones		*/
	.endr

	.section .note.GNU-stack,"",@progbits
