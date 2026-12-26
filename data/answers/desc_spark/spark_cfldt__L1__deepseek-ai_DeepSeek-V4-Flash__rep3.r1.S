	.globl spark_cfldt
	.text

# spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

spark_cfldt:
	pushq	%rbp
	movq	%rsp, %rbp

	/* xmm2 = running maxrate, init 0 */
	xorpd	%xmm2, %xmm2

	/* rcx = pointer to q */
	movq	%rsi, %rcx

	/* counter i = 0 */
	xorl	%eax, %eax

.Lloop:
	/* offset = i * 56 */
	imulq	$56, %rax, %rdx

	/* ptr = q + offset */
	leaq	(%rsi,%rdx), %rcx

	/* Load rho = q[7*i] */
	movsd	(%rcx), %xmm4

	/* Load u = q[7*i+1] */
	movsd	8(%rcx), %xmm5

	/* Load p = q[7*i+4] */
	movsd	32(%rcx), %xmm6

	/* Load gamma = q[7*i+5] */
	movsd	40(%rcx), %xmm7

	/* gamma * p */
	mulsd	%xmm7, %xmm6

	/* gamma * p / rho */
	divsd	%xmm4, %xmm6

	/* sqrt(gamma * p / rho) */
	sqrtsd	%xmm6, %xmm6

	/* |u| */
	andpd	.Labsmask(%rip), %xmm5

	/* |u| + sqrt(...) */
	addsd	%xmm5, %xmm6

	/* divide by dx */
	divsd	%xmm0, %xmm6

	/* if rate > maxrate, update */
	ucomisd	%xmm2, %xmm6
	jbe	.Lskip_update
	movapd	%xmm6, %xmm2
.Lskip_update:

	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lloop

	/* if maxrate == 0, return DBL_MAX */
	xorpd	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	je	.Lreturn_dblmax

	/* return cfl / maxrate */
	movsd	%xmm1, %xmm0
	divsd	%xmm2, %xmm0
	jmp	.Ldone

.Lreturn_dblmax:
	movq	.Ldblmax(%rip), %xmm0

.Ldone:
	popq	%rbp
	ret

	.section .rodata
	.align 8
.Labsmask:
	.quad	0x7FFFFFFFFFFFFFFF
.Ldblmax:
	.quad	0x7FEFFFFFFFFFFFFF   /* DBL_MAX */
