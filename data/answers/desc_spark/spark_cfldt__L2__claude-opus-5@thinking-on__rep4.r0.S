	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function

/* ---- process 4 consecutive cells starting at byte \off from %rsi ----
 * clobbers ymm0-ymm7, accumulates |u|+sqrt(gamma*p/rho) maxima into \acc
 * uses ymm15 = abs mask
 */
.macro BLOCK off, acc
	vmovupd		\off+0(%rsi), %xmm0		/* rho0,u0  */
	vinsertf128	$1, \off+56(%rsi), %ymm0, %ymm0	/* rho1,u1  */
	vmovupd		\off+112(%rsi), %xmm1		/* rho2,u2  */
	vinsertf128	$1, \off+168(%rsi), %ymm1, %ymm1/* rho3,u3  */
	vmovupd		\off+32(%rsi), %xmm2		/* p0,g0    */
	vinsertf128	$1, \off+88(%rsi), %ymm2, %ymm2	/* p1,g1    */
	vmovupd		\off+144(%rsi), %xmm3		/* p2,g2    */
	vinsertf128	$1, \off+200(%rsi), %ymm3, %ymm3/* p3,g3    */
	vunpcklpd	%ymm1, %ymm0, %ymm4		/* rho (0,2,1,3) */
	vunpckhpd	%ymm1, %ymm0, %ymm5		/* u   (0,2,1,3) */
	vunpcklpd	%ymm3, %ymm2, %ymm6		/* p   (0,2,1,3) */
	vunpckhpd	%ymm3, %ymm2, %ymm7		/* g   (0,2,1,3) */
	vmulpd		%ymm6, %ymm7, %ymm6		/* gamma*p       */
	vdivpd		%ymm4, %ymm6, %ymm6		/* a2 = g*p/rho  */
	vsqrtpd		%ymm6, %ymm6			/* a             */
	vandpd		%ymm15, %ymm5, %ymm5		/* |u|           */
	vaddpd		%ymm6, %ymm5, %ymm5		/* s = |u| + a   */
	vmaxpd		%ymm5, \acc, \acc
.endm

spark_cfldt:
	.cfi_startproc
	/* xmm0 = dx, xmm1 = cfl, rdi = n, rsi = q */
	vmovsd		.LCone(%rip), %xmm12
	vdivsd		%xmm0, %xmm12, %xmm12		/* lambda = 1.0/dx */
	vmovapd		%xmm1, %xmm13			/* cfl             */
	vbroadcastsd	.LCabs(%rip), %ymm15		/* 0x7fff... mask  */
	vxorpd		%xmm11, %xmm11, %xmm11		/* acc0 = 0 (ymm)  */
	vxorpd		%xmm10, %xmm10, %xmm10		/* acc1 = 0 (ymm)  */

	movq		%rdi, %rcx			/* remaining cells */
	cmpq		$8, %rcx
	jb		.Lcheck4
	.p2align 4
.Lloop8:
	BLOCK	0,   %ymm11
	BLOCK	224, %ymm10
	addq		$448, %rsi
	subq		$8, %rcx
	cmpq		$8, %rcx
	jae		.Lloop8

.Lcheck4:
	cmpq		$4, %rcx
	jb		.Lreduce
	BLOCK	0, %ymm11
	addq		$224, %rsi
	subq		$4, %rcx

.Lreduce:
	/* horizontal max of the two 256-bit accumulators -> scalar xmm11 */
	vmaxpd		%ymm10, %ymm11, %ymm11
	vextractf128	$1, %ymm11, %xmm0
	vmaxpd		%xmm0, %xmm11, %xmm11
	vunpckhpd	%xmm11, %xmm11, %xmm0
	vmaxsd		%xmm0, %xmm11, %xmm11

	testq		%rcx, %rcx
	je		.Lfinish
	.p2align 4
.Lscalar:
	vmovsd		40(%rsi), %xmm0			/* gamma        */
	vmulsd		32(%rsi), %xmm0, %xmm0		/* gamma*p      */
	vdivsd		(%rsi), %xmm0, %xmm0		/* /rho         */
	vsqrtsd		%xmm0, %xmm0, %xmm0		/* a            */
	vmovsd		8(%rsi), %xmm1			/* u            */
	vandpd		%xmm15, %xmm1, %xmm1		/* |u|          */
	vaddsd		%xmm0, %xmm1, %xmm1		/* s            */
	vmaxsd		%xmm1, %xmm11, %xmm11
	addq		$56, %rsi
	decq		%rcx
	jnz		.Lscalar

.Lfinish:
	vmulsd		%xmm12, %xmm11, %xmm11		/* R* = smax*lambda */
	vxorpd		%xmm0, %xmm0, %xmm0
	vucomisd	%xmm0, %xmm11
	je		.Lzero
	vdivsd		%xmm11, %xmm13, %xmm0		/* cfl / R*        */
	vzeroupper
	ret
.Lzero:
	vmovsd		.LCdblmax(%rip), %xmm0
	vzeroupper
	ret
	.cfi_endproc
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align 3
.LCone:
	.quad	0x3ff0000000000000		/* 1.0      */
.LCabs:
	.quad	0x7fffffffffffffff		/* abs mask */
.LCdblmax:
	.quad	0x7fefffffffffffff		/* DBL_MAX  */

	.section	.note.GNU-stack,"",@progbits
