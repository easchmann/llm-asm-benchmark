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
	pushq	%r11

	movq	%rdi, %rbx      /* n */
	movq	%rsi, %r12     /* q */
	movq	%rdx, %r13     /* flat */
	xorl	%r14d, %r14d   /* i = 0 */

.L2:
	cmpq	%rbx, %r14
	jge	.L3

	/* m = 1.0 */
	movsd	$L1.0(%rip), %xmm8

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
	/* p is at offset 48 within each cell (indices: 0:density, 1:u, 2:v, 3:w, 4:p, 5:gamma, 6:internal energy) */
	/* So p[j] is at base_j + 48 */
	/* p[j+1] is at base_j + 56 + 48 = base_j + 104 */
	/* p[j-1] is at base_j - 56 + 48 = base_j - 8 */
	movsd	104(%rax), %xmm9    /* p[j+1] */
	movsd	-8(%rax), %xmm10    /* p[j-1] */
	subsd	%xmm10, %xmm9
	movsd	%xmm9, %xmm11
	comisd	$L0.0(%rip), %xmm9
	jns	.L5
	movl	$0x80000000, %eax
	movd	%eax, %xmm10
	andpd	%xmm10, %xmm11
.L5:
	/* xmm11 = d1 */

	/* d2 = |p[j+2] - p[j-2]| */
	/* p[j+2] is at base_j + 112 + 48 = base_j + 160 */
	/* p[j-2] is at base_j - 112 + 48 = base_j - 64 */
	movsd	160(%rax), %xmm9    /* p[j+2] */
	movsd	-64(%rax), %xmm10   /* p[j-2] */
	subsd	%xmm10, %xmm9
	movsd	%xmm9, %xmm12
	comisd	$L0.0(%rip), %xmm9
	jns	.L6
	movl	$0x80000000, %eax
	movd	%eax, %xmm10
	andpd	%xmm10, %xmm12
.L6:
	/* xmm12 = d2 */

	/* max(d2, 1e-99) */
	movsd	$L1e99(%rip), %xmm16
	maxsd	%xmm12, %xmm16

	/* beta = d1 / max(d2, 1e-99) */
	movsd	%xmm11, %xmm13
	divsd	%xmm16, %xmm13       /* xmm13 = beta */

	/* gamma[j] * p[j] */
	/* gamma is at offset 40, p is at offset 48 */
	movsd	40(%rax), %xmm9     /* gamma[j] */
	movsd	48(%rax), %xmm10    /* p[j] */
	mulsd	%xmm10, %xmm9       /* xmm9 = gamma[j]*p[j] */

	/* z = d1 / (gamma[j]*p[j]) */
	movsd	%xmm11, %xmm14
	divsd	%xmm9, %xmm14       /* xmm14 = z */

	/* f_base = max(0, min(1, (0.85-beta)/0.10)) */
	movsd	$L0.85(%rip), %xmm15  /* 0.85 */
	subsd	%xmm13, %xmm15      /* 0.85 - beta */
	movsd	$L0.10(%rip), %xmm16
	divsd	%xmm16, %xmm15      /* (0.85-beta)/0.10 */
	movsd	$L1.0(%rip), %xmm16
	minsd	%xmm16, %xmm15
	movsd	$L0.0(%rip), %xmm16
	maxsd	%xmm16, %xmm15      /* xmm15 = f_base */

	/* Check u[j+1] < u[j-1] */
	/* x-velocity (u) is at offset 8 */
	/* u[j+1] is at base_j + 56 + 8 = base_j + 64 */
	/* u[j-1] is at base_j - 56 + 8 = base_j - 48 */
	movsd	64(%rax), %xmm9     /* u[j+1] */
	movsd	-48(%rax), %xmm10   /* u[j-1] */
	comisd	%xmm10, %xmm9
	jnl	.L8

	/* u[j+1] < u[j-1]: f_z = max(0, min(1, (0.75-z)/0.5)) */
	movsd	$L0.75(%rip), %xmm16  /* 0.75 */
	subsd	%xmm14, %xmm16      /* 0.75 - z */
	movsd	$L0.50(%rip), %xmm17
	divsd	%xmm17, %xmm16      /* (0.75-z)/0.5 */
	movsd	$L1.0(%rip), %xmm17
	minsd	%xmm17, %xmm16
	movsd	$L0.0(%rip), %xmm17
	maxsd	%xmm17, %xmm16      /* xmm16 = f_z */
	/* f = max(f_base, f_z) = max(xmm15, xmm16) */
	maxsd	%xmm16, %xmm15      /* xmm15 = f */
	jmp	.L9

.L8:
	/* u[j+1] >= u[j-1]: f = 1 */
	movsd	$L1.0(%rip), %xmm15

.L9:
	/* m = min(m, f) */
	minsd	%xmm15, %xmm8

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
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leaveq
	ret

	.section .rodata
	.align 8
$L1e99:
	.quad	0x3050229222000000  /* 1e-99 */
$L0.85:
	.quad	0x3FE5555555555555  /* 0.85 */
$L0.75:
	.quad	0x3FE999999999999A  /* 0.75 */
$L1.0:
	.quad	0x3FF0000000000000  /* 1.0 */
$L0.0:
	.quad	0x0000000000000000  /* 0.0 */
$L0.10:
	.quad	0x3FB999999999999A  /* 0.10 */
$L0.50:
	.quad	0x3FEAAAAAAAAAAAB  /* 0.50 */

	.section .note.GNU-stack,"",@progbits
