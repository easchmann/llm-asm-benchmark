/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * System V AMD64 ABI:  rdi = n,  rsi = q,  xmm0 = dx,  xmm1 = cfl
 *
 * q[] has n cells of 7 doubles each (no guard cells), beginning at
 *   q[7*i + 0] = rho, q[7*i + 1] = u, q[7*i + 2] = v, q[7*i + 3] = w,
 *   q[7*i + 4] = p,   q[7*i + 5] = gamma, q[7*i + 6] = internal energy.
 *
 * Per cell:  lambda = 1/dx
 *            s      = |u| + sqrt(gamma*p/rho)
 *            R      = s*lambda
 *            R*     = max(0, max_i R_i)
 * Result   = cfl / R*   (or DBL_MAX when R* == 0).
 *
 * Cells are processed two at a time with SSE2/AVX scalar-vector code:
 * the four needed values of a cell are 56 bytes apart from the next
 * cell's ones, so two unaligned 128-bit loads fetch (rho, u) and
 * (p, gamma) of each cell and unpacks build 2-wide vectors.
 */

	.section .rodata
	.align 16
.Lcf_abs:			/* sign-bit clear mask (|x|) */
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lcf_one:
	.double	1.0
.Lcf_dblmax:
	.quad	0x7fefffffffffffff	/* DBL_MAX */

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.p2align 4
spark_cfldt:
	/* lambda = 1.0 / dx, duplicated over both 64-bit lanes */
	vmovsd		.Lcf_one(%rip), %xmm2
	vdivsd		%xmm0, %xmm2, %xmm2
	vmovddup	%xmm2, %xmm2

	/* keep cfl untouched through the whole computation */
	vmovapd		%xmm1, %xmm10

	/* running maximum R*, two lanes, starts at 0 */
	vpxor		%xmm6, %xmm6, %xmm6

	movq		%rdi, %rcx	/* rcx = cells still to do */
	cmpq		$2, %rcx
	jl		.Lcf_reduce	/* n == 0 or 1: skip the pair loop */

	.p2align 4
.Lcf_loop:
	/* two cells: i = (rsi), j = (rsi+56) */
	vmovupd		(%rsi), %xmm0	/* (rho_i , u_i)   */
	vmovupd		32(%rsi), %xmm1	/* (p_i , gamma_i) */
	vmovupd		56(%rsi), %xmm3	/* (rho_j , u_j)   */
	vmovupd		88(%rsi), %xmm4	/* (p_j , gamma_j) */

	/* build 2-wide vectors: {i, j} */
	vunpcklpd	%xmm3, %xmm0, %xmm5	/* rho */
	vunpckhpd	%xmm3, %xmm0, %xmm0	/* u   */
	vunpcklpd	%xmm4, %xmm1, %xmm3	/* p   */
	vunpckhpd	%xmm4, %xmm1, %xmm1	/* gamma */

	vandpd		.Lcf_abs(%rip), %xmm0, %xmm0	/* |u| */
	vmulpd		%xmm3, %xmm1, %xmm1		/* gamma*p */
	vdivpd		%xmm5, %xmm1, %xmm1		/* a^2 */
	vsqrtpd		%xmm1, %xmm1			/* |a| */
	vaddpd		%xmm1, %xmm0, %xmm0		/* s = |u| + |a| */
	vmulpd		%xmm2, %xmm0, %xmm0		/* R = s*lambda */
	vmaxpd		%xmm0, %xmm6, %xmm6		/* running max */

	addq		$112, %rsi		/* 2 cells * 56 bytes */
	subq		$2, %rcx
	cmpq		$2, %rcx
	jge		.Lcf_loop

	/* fold the two lanes of the running maximum into xmm8 */
.Lcf_reduce:
	vunpckhpd	%xmm6, %xmm6, %xmm7
	vmaxsd		%xmm7, %xmm6, %xmm8

	/* at most one cell may be left over */
	testq		%rcx, %rcx
	jle		.Lcf_done

	/* single leftover cell */
	vmovsd		(%rsi), %xmm0		/* rho */
	vmovsd		8(%rsi), %xmm1		/* u */
	vmovsd		32(%rsi), %xmm3		/* p */
	vmovsd		40(%rsi), %xmm4		/* gamma */
	vandpd		.Lcf_abs(%rip), %xmm1, %xmm1	/* |u| */
	vmulsd		%xmm3, %xmm4, %xmm4		/* gamma*p */
	vdivsd		%xmm0, %xmm4, %xmm4		/* a^2 */
	vsqrtsd		%xmm4, %xmm4, %xmm4		/* |a| */
	vaddsd		%xmm4, %xmm1, %xmm1		/* s */
	vmulsd		%xmm2, %xmm1, %xmm1		/* R = s*lambda */
	vmaxsd		%xmm1, %xmm8, %xmm8		/* R* = max */

.Lcf_done:
	/* R* != 0 ?  (R* is always >= 0 here, so a bit test is exact) */
	vmovq		%xmm8, %rax
	testq		%rax, %rax
	je		.Lcf_ret_max

	vdivsd		%xmm8, %xmm10, %xmm0		/* cfl / R* */
	ret

.Lcf_ret_max:
	vmovsd		.Lcf_dblmax(%rip), %xmm0	/* DBL_MAX */
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section .note.GNU-stack,"",@progbits
