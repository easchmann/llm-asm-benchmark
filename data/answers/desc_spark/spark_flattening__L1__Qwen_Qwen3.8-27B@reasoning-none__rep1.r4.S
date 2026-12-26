	.text
	.globl spark_flattening
	.type spark_flattening, @function

spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx      /* n */
	movq	%rsi, %r12     /* q */
	movq	%rdx, %r13     /* flat */
	xorl	%r14d, %r14d   /* i = 0 */

	/* Constants in .rodata, loaded into xmm registers */
	movsd	.LC0(%rip), %xmm6   /* 1e-99 */
	movsd	.LC1(%rip), %xmm7   /* 0.85 */
	movsd	.LC2(%rip), %xmm0   /* 0.75 */
	movsd	.LC3(%rip), %xmm1   /* 0.25 */
	movsd	.LC4(%rip), %xmm2   /* 1.0 */
	movsd	.LC5(%rip), %xmm3   /* 0.0 */
	movsd	.LC6(%rip), %xmm4   /* 0.10 */
	movsd	.LC7(%rip), %xmm5   /* 0.50 */

.L2:
	cmpq	%rbx, %r14
	jge	.L3

	/* m = 1.0 */
	movsd	.LC4(%rip), %xmm8

	/* j goes from i-1 to i+1 */
	movq	%r14, %r15
	subq	$1, %r15

.L4:
	/* r15 = j */
	/* Compute base address of cell j in q: q + 56*(j+3) */
	movq	%r15, %rax
	addq	$3, %rax
	imulq	$56, %rax
	addq	%r12, %rax   /* rax = base of cell j */

	/* d1 = |p[j+1] - p[j-1]| */
	movsd	88(%rax), %xmm9    /* p[j+1]: offset 56+32=88 */
	movsd	-24(%rax), %xmm10  /* p[j-1]: offset -56+32=-24 */
	subsd	%xmm10, %xmm9
	movsd	%xmm9, %xmm11
	comisd	.LC5(%rip), %xmm9
	jns	.L5
	/* Negate to get absolute value: XOR sign bit */
	movl	$0x80000000, %eax
	movd	%eax, %xmm10
	andpd	%xmm10, %xmm11
.L5:
	/* xmm11 = d1 */

	/* d2 = |p[j+2] - p[j-2]| */
	movsd	144(%rax), %xmm9   /* p[j+2]: offset 112+32=144 */
	movsd	-80(%rax), %xmm10  /* p[j-2]: offset -112+32=-80 */
	subsd	%xmm10, %xmm9
	movsd	%xmm9, %xmm12
	comisd	.LC5(%rip), %xmm9
	jns	.L6
	movl	$0x80000000, %eax
	movd	%eax, %xmm10
	andpd	%xmm10, %xmm12
.L6:
	/* xmm12 = d2 */

	/* max(d2, 1e-99) */
	maxsd	%xmm6, %xmm12

	/* beta = d1 / max(d2, 1e-99) */
	movsd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13       /* xmm13 = beta */

	/* gamma[j] * p[j] */
	movsd	40(%rax), %xmm9    /* gamma[j] */
	movsd	32(%rax), %xmm10   /* p[j] */
	mulsd	%xmm10, %xmm9       /* xmm9 = gamma[j]*p[j] */

	/* z = d1 / (gamma[j]*p[j]) */
	movsd	%xmm11, %xmm14
	divsd	%xmm9, %xmm14       /* xmm14 = z */

	/* f_base = max(0, min(1, (0.85-beta)/0.10)) */
	subsd	%xmm13, %xmm7       /* 0.85 - beta */
	divsd	%xmm4, %xmm7        /* (0.85-beta)/0.10 */
	minsd	%xmm2, %xmm7
	maxsd	%xmm3, %xmm7        /* xmm7 = f_base */

	/* Check u[j+1] < u[j-1] */
	movsd	64(%rax), %xmm9     /* u[j+1]: offset 56+8=64 */
	movsd	-48(%rax), %xmm10   /* u[j-1]: offset -56+8=-48 */
	comisd	%xmm10, %xmm9
	jnl	.L8

	/* u[j+1] < u[j-1]: f_z = max(0, min(1, (0.75-z)/0.5)) */
	subsd	%xmm14, %xmm0       /* 0.75 - z */
	divsd	%xmm5, %xmm0        /* (0.75-z)/0.5 */
	minsd	%xmm2, %xmm0
	maxsd	%xmm3, %xmm0        /* xmm0 = f_z */
	maxsd	%xmm0, %xmm7        /* xmm7 = f = max(f_base, f_z) */
	jmp	.L9

.L8:
	/* u[j+1] >= u[j-1]: f = 1 */
	movsd	.LC4(%rip), %xmm7

.L9:
	/* m = min(m, f) */
	minsd	%xmm7, %xmm8

	addq	$1, %r15
	movq	%r14, %rax
	addq	$2, %rax
	cmpq	%rax, %r15
	jge	.L10
	jmp	.L4

.L10:
	/* flat[i] = m */
	movsd	%xmm8, (%r13,%r14,8)
	addq	$1, %r14
	jmp	.L2

.L3:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leaveq
	ret

	.section .rodata
	.align 8
.LC0:
	.quad	0x3050229222000000  /* 1e-99 */
.LC1:
	.quad	0x3FE5555555555555  /* 0.85 */
.LC2:
	.quad	0x3FE999999999999A  /* 0.75 */
.LC3:
	.quad	0x3FC999999999999A  /* 0.25 */
.LC4:
	.quad	0x3FF0000000000000  /* 1.0 */
.LC5:
	.quad	0x0000000000000000  /* 0.0 */
.LC6:
	.quad	0x3FB999999999999A  /* 0.10 */
.LC7:
	.quad	0x3FEAAAAAAAAAAAB  /* 0.50 */

	.section .note.GNU-stack,"",@progbits
