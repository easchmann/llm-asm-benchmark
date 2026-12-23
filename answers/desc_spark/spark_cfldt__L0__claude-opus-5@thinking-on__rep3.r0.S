/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * call-id: 648292
 */

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.align	16
spark_cfldt:
	/* inv = 1.0 / dx */
	vmovsd		.LC_one(%rip), %xmm2
	vdivsd		%xmm0, %xmm2, %xmm2		/* xmm2 = 1.0/dx          */
	vbroadcastsd	%xmm2, %ymm2			/* ymm2 = inv (4 copies)  */
	vxorpd		%xmm3, %xmm3, %xmm3		/* maxrate accumulator    */
	vbroadcastsd	.LC_abs(%rip), %ymm4		/* abs-value mask         */

	movq		%rdi, %rcx
	movq		%rdi, %rdx
	shrq		$2, %rcx			/* rcx = n/4 blocks       */
	andq		$3, %rdx			/* rdx = n%4 leftovers    */
	testq		%rcx, %rcx
	je		.Ltail

	.p2align 4
.Lloop4:
	/* cell k occupies 56 bytes: [0]=dens [8]=velx [32]=pres [40]=gamc */
	vmovupd		  0(%rsi), %xmm5		/* (d0,u0) */
	vmovupd		 56(%rsi), %xmm6		/* (d1,u1) */
	vmovupd		 32(%rsi), %xmm7		/* (p0,g0) */
	vmovupd		 88(%rsi), %xmm8		/* (p1,g1) */
	vmovupd		112(%rsi), %xmm9		/* (d2,u2) */
	vmovupd		168(%rsi), %xmm10		/* (d3,u3) */
	vmovupd		144(%rsi), %xmm11		/* (p2,g2) */
	vmovupd		200(%rsi), %xmm12		/* (p3,g3) */

	vunpcklpd	%xmm6,  %xmm5,  %xmm13		/* (d0,d1) */
	vunpckhpd	%xmm6,  %xmm5,  %xmm14		/* (u0,u1) */
	vunpcklpd	%xmm8,  %xmm7,  %xmm5		/* (p0,p1) */
	vunpckhpd	%xmm8,  %xmm7,  %xmm6		/* (g0,g1) */
	vunpcklpd	%xmm10, %xmm9,  %xmm7		/* (d2,d3) */
	vunpckhpd	%xmm10, %xmm9,  %xmm8		/* (u2,u3) */
	vunpcklpd	%xmm12, %xmm11, %xmm9		/* (p2,p3) */
	vunpckhpd	%xmm12, %xmm11, %xmm10		/* (g2,g3) */

	vinsertf128	$1, %xmm7,  %ymm13, %ymm13	/* dens x4  */
	vinsertf128	$1, %xmm8,  %ymm14, %ymm14	/* velx x4  */
	vinsertf128	$1, %xmm9,  %ymm5,  %ymm5	/* pres x4  */
	vinsertf128	$1, %xmm10, %ymm6,  %ymm6	/* gamc x4  */

	vmulpd		%ymm5,  %ymm6,  %ymm5		/* gamc*pres          */
	vdivpd		%ymm13, %ymm5,  %ymm5		/* / dens             */
	vsqrtpd		%ymm5,  %ymm5			/* sqrt(...)          */
	vandpd		%ymm4,  %ymm14, %ymm14		/* |velx|             */
	vaddpd		%ymm5,  %ymm14, %ymm5		/* u + sqrt(...)      */
	vmulpd		%ymm2,  %ymm5,  %ymm5		/* * inv  = rate      */
	vmaxpd		%ymm3,  %ymm5,  %ymm3		/* acc = max(rate,acc)*/

	addq		$224, %rsi
	decq		%rcx
	jne		.Lloop4

	/* horizontal max of the 4 lanes */
	vextractf128	$1, %ymm3, %xmm5
	vmaxpd		%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vmaxpd		%xmm5, %xmm3, %xmm3

.Ltail:
	testq		%rdx, %rdx
	je		.Ldone

	.p2align 4
.Lloop1:
	vmovsd		32(%rsi), %xmm5			/* pres            */
	vmulsd		40(%rsi), %xmm5, %xmm5		/* * gamc          */
	vdivsd		  (%rsi), %xmm5, %xmm5		/* / dens          */
	vsqrtsd		%xmm5, %xmm5, %xmm5
	vmovsd		 8(%rsi), %xmm6			/* velx            */
	vandpd		%xmm4, %xmm6, %xmm6		/* |velx|          */
	vaddsd		%xmm5, %xmm6, %xmm5
	vmulsd		%xmm2, %xmm5, %xmm5		/* * inv  = rate   */
	vmaxsd		%xmm3, %xmm5, %xmm3
	addq		$56, %rsi
	decq		%rdx
	jne		.Lloop1

.Ldone:
	vzeroupper
	vxorpd		%xmm5, %xmm5, %xmm5
	vucomisd	%xmm5, %xmm3
	je		.Lzero				/* maxrate == 0 (or NaN) */
	vdivsd		%xmm3, %xmm1, %xmm0		/* cfl / maxrate         */
	ret
.Lzero:
	vmovsd		.LC_dblmax(%rip), %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LC_one:
	.quad	0x3ff0000000000000		/* 1.0      */
.LC_abs:
	.quad	0x7fffffffffffffff		/* abs mask */
.LC_dblmax:
	.quad	0x7fefffffffffffff		/* DBL_MAX  */

	.section	.note.GNU-stack,"",@progbits
