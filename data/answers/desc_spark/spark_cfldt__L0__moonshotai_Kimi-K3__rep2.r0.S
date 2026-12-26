/* spark_cfldt.S
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64 calling convention:
 *   rdi  = n    (number of cells, n >= 1)
 *   rsi  = q    (7 doubles per cell: DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE)
 *   xmm0 = dx
 *   xmm1 = cfl
 *   result returned in xmm0
 */

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.p2align 4
spark_cfldt:
	vmovsd		.Lone(%rip), %xmm2	/* 1.0 */
	vdivsd		%xmm0, %xmm2, %xmm2	/* xmm2 = inv = 1.0 / dx */
	vxorpd		%xmm3, %xmm3, %xmm3	/* xmm3 = maxrate = 0.0 */
	vmovapd		.Labs(%rip), %xmm7	/* mask to clear the sign bit */
	movq		%rdi, %rax		/* cell counter */

	.p2align 4
.Lloop:
	vmovsd		8(%rsi), %xmm4		/* c[VELX] */
	vandpd		%xmm7, %xmm4, %xmm4	/* u = |velx| */
	vmovsd		40(%rsi), %xmm5		/* c[GAMC] */
	vmulsd		32(%rsi), %xmm5, %xmm5	/* gamma * pressure */
	vdivsd		(%rsi), %xmm5, %xmm5	/* / density */
	vsqrtsd		%xmm5, %xmm5, %xmm5	/* sound speed */
	vaddsd		%xmm5, %xmm4, %xmm4	/* u + cs */
	vmulsd		%xmm2, %xmm4, %xmm4	/* rate = (u + cs) * inv */

	vmulsd		%xmm1, %xmm4, %xmm5	/* rate * cfl */
	vmulsd		%xmm1, %xmm3, %xmm6	/* maxrate * cfl */
	vucomisd	%xmm6, %xmm5		/* (rate*cfl) > (maxrate*cfl) ? */
	jbe		.Lskip			/* not strictly greater: keep old */
	vmovapd		%xmm4, %xmm3		/* maxrate = rate */
.Lskip:
	addq		$56, %rsi		/* advance to next cell (7 doubles) */
	decq		%rax
	jnz		.Lloop

	vxorpd		%xmm0, %xmm0, %xmm0
	vucomisd	%xmm0, %xmm3		/* maxrate == 0.0 ? */
	je		.Lmax
	vdivsd		%xmm3, %xmm1, %xmm0	/* return cfl / maxrate */
	ret
.Lmax:
	movabsq		$0x7fefffffffffffff, %rax	/* DBL_MAX */
	vmovq		%rax, %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align 4
.Labs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0

	.section .note.GNU-stack,"",@progbits
