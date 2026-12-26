	.section .rodata
.LC0:
	.quad	1e-99
.LC1:
	.quad	0.85
.LC2:
	.quad	0.75
.LC3:
	.quad	0.25
.LC4:
	.quad	1.0
.LC5:
	.quad	0.0
.LC6:
	.quad	0.10
.LC7:
	.quad	0.50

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

.L2:
	cmpq	%rbx, %r14
	jge	.L3

	/* m = 1.0 */
	movsd	.LC4(%rip), %xmm0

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

	/* Get pressures and x-velocities */
	/* p[j-1] at rax-56+32, p[j] at rax+32, p[j+1] at rax+56+32 */
	/* p[j-2] at rax-112+32, p[j+2] at rax+112+32 */
	/* u[j-1] at rax-56+8, u[j+1] at rax+56+8 */
	/* gamma[j] at rax+40 */

	/* d1 = |p[j+1] - p[j-1]| */
	movsd	88(%rax), %xmm1    /* p[j+1]: offset 56+32=88 */
	movsd	-24(%rax), %xmm2   /* p[j-1]: offset -56+32=-24 */
	subsd	%xmm2, %xmm1
	movsd	%xmm1, %xmm3
	comisd	.LC5(%rip), %xmm1
	jns	.L5
	xorl	$0x80000000, %xmm3
.L5:
	/* xmm3 = d1 */

	/* d2 = |p[j+2] - p[j-2]| */
	movsd	144(%rax), %xmm1   /* p[j+2]: offset 112+32=144 */
	movsd	-80(%rax), %xmm2   /* p[j-2]: offset -112+32=-80 */
	subsd	%xmm2, %xmm1
	movsd	%xmm1, %xmm5
	comisd	.LC5(%rip), %xmm1
	jns	.L6
	xorl	$0x80000000, %xmm5
.L6:
	/* xmm5 = d2 */

	/* max(d2, 1e-99) */
	movsd	.LC0(%rip), %xmm6
	maxsd	%xmm6, %xmm5

	/* beta = d1 / max(d2, 1e-99) */
	movsd	%xmm3, %xmm7
	divsd	%xmm5, %xmm7       /* xmm7 = beta */

	/* gamma[j] * p[j] */
	movsd	40(%rax), %xmm1    /* gamma[j] */
	movsd	32(%rax), %xmm2    /* p[j] */
	mulsd	%xmm2, %xmm1       /* xmm1 = gamma[j]*p[j] */

	/* z = d1 / (gamma[j]*p[j]) */
	movsd	%xmm3, %xmm6
	divsd	%xmm1, %xmm6       /* xmm6 = z */

	/* f_base = max(0, min(1, (0.85-beta)/0.10)) */
	movsd	.LC1(%rip), %xmm2
	subsd	%xmm7, %xmm2       /* 0.85 - beta */
	movsd	.LC6(%rip), %xmm1
	divsd	%xmm1, %xmm2       /* (0.85-beta)/0.10 */
	movsd	.LC4(%rip), %xmm1
	minsd	%xmm1, %xmm2
	movsd	.LC5(%rip), %xmm1
	maxsd	%xmm1, %xmm2       /* xmm2 = f_base */

	/* Check u[j+1] < u[j-1] */
	movsd	64(%rax), %xmm1     /* u[j+1]: offset 56+8=64 */
	movsd	-48(%rax), %xmm3    /* u[j-1]: offset -56+8=-48 */
	comisd	%xmm3, %xmm1
	jnl	.L8

	/* u[j+1] < u[j-1]: f_z = max(0, min(1, (0.75-z)/0.5)) */
	movsd	.LC2(%rip), %xmm1
	subsd	%xmm6, %xmm1       /* 0.75 - z */
	movsd	.LC7(%rip), %xmm3
	divsd	%xmm3, %xmm1       /* (0.75-z)/0.5 */
	movsd	.LC4(%rip), %xmm3
	minsd	%xmm3, %xmm1
	movsd	.LC5(%rip), %xmm3
	maxsd	%xmm3, %xmm1       /* xmm1 = f_z */
	maxsd	%xmm1, %xmm2       /* xmm2 = f = max(f_base, f_z) */
	jmp	.L9

.L8:
	/* u[j+1] >= u[j-1]: f = 1 */
	movsd	.LC4(%rip), %xmm2

.L9:
	/* m = min(m, f) */
	minsd	%xmm2, %xmm0

	addq	$1, %r15
	movq	%r14, %rax
	addq	$2, %rax
	cmpq	%rax, %r15
	jge	.L10
	jmp	.L4

.L10:
	/* flat[i] = m */
	movsd	%xmm0, (%r13,%r14,8)
	addq	$1, %r14
	jmp	.L2

.L3:
	leaveq
	ret

	.size spark_flattening, .-spark_flattening
