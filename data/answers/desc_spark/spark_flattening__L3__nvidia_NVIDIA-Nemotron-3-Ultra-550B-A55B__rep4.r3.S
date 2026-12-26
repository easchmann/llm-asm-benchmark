.section .rodata
.align 16
.Lconst_1e99:
	.double 1e-99
.Lconst_10:
	.double 10.0
.Lconst_8_5:
	.double 8.5
.Lconst_0:
	.double 0.0
.Lconst_1:
	.double 1.0
.Lconst_2:
	.double 2.0
.Lconst_1_5:
	.double 1.5
.Lconst_abs_mask:
	.quad 0x7FFFFFFFFFFFFFFF

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function

.macro COMPUTE_VAL j_reg
	/* j_reg: GP register holding j (64-bit) */
	/* Uses temporaries: %rax, %rbx, %xmm1-%xmm7 */
	/* Constant registers: %xmm8 (1e-99), %xmm9 (10.0), %xmm10 (8.5), */
	/*                     %xmm11 (0.0), %xmm12 (1.0), %xmm13 (2.0), */
	/*                     %xmm14 (1.5), %xmm15 (abs_mask) */
	/* %r8 holds q + 168 */
	/* %xmm0 holds min_val (updated at the end) */

	/* base_j = q + 168 + j*56 */
	mov %rax, \j_reg
	imul $56, %rax, %rax
	add %r8, %rax

	/* p_j, gamma_j */
	movsd 32(%rax), %xmm1
	movsd 40(%rax), %xmm2

	/* j-2: base_jm2 = base_j - 112 */
	lea -112(%rax), %rbx
	movsd 32(%rbx), %xmm3		/* p_jm2 */

	/* j+2: base_jp2 = base_j + 112 */
	lea 112(%rax), %rbx
	movsd 32(%rbx), %xmm4		/* p_jp2 */

	/* d2 = |p_jp2 - p_jm2| */
	movsd %xmm4, %xmm5
	subsd %xmm3, %xmm5
	andpd %xmm15, %xmm5
	maxsd %xmm8, %xmm5		/* max(d2, 1e-99) */

	/* j-1: base_jm1 = base_j - 56 */
	lea -56(%rax), %rbx
	movsd 32(%rbx), %xmm3		/* p_jm1 */
	movsd 8(%rbx), %xmm4		/* vx_jm1 */

	/* j+1: base_jp1 = base_j + 56 */
	lea 56(%rax), %rbx
	movsd 32(%rbx), %xmm6		/* p_jp1 */
	movsd 8(%rbx), %xmm7		/* vx_jp1 */

	/* d = |p_jp1 - p_jm1| */
	movsd %xmm6, %xmm6
	subsd %xmm3, %xmm6
	andpd %xmm15, %xmm6

	/* beta = d / d2 */
	divsd %xmm5, %xmm6		/* %xmm6 = beta */
	movsd %xmm6, %xmm5		/* save beta */

	/* z = d / (gamma_j * p_j) */
	mulsd %xmm1, %xmm2		/* gamma_j * p_j */
	divsd %xmm2, %xmm6		/* %xmm6 = z */

	/* Condition: if vx_jp1 < vx_jm1 */
	ucomisd %xmm7, %xmm4
	jae .Lelse_\@		/* if vx_jp1 >= vx_jm1, val = 1 */

	/* True branch: compute A and B */
	/* A = 8.5 - 10*beta */
	mulsd %xmm9, %xmm5		/* 10*beta */
	movsd %xmm10, %xmm3		/* 8.5 */
	subsd %xmm5, %xmm3		/* A */
	/* clamp A to [0,1] */
	maxsd %xmm11, %xmm3
	minsd %xmm12, %xmm3

	/* B = 1.5 - 2*z */
	mulsd %xmm13, %xmm6		/* 2*z */
	movsd %xmm14, %xmm4		/* 1.5 */
	subsd %xmm6, %xmm4		/* B */
	/* cap B at 1 */
	minsd %xmm12, %xmm4

	/* val = max(A, B) */
	maxsd %xmm4, %xmm3
	movsd %xmm3, %xmm1
	jmp .Ldone_\@

.Lelse_\@:
	/* val = 1.0 */
	movsd %xmm12, %xmm1

.Ldone_\@:
	/* min_val = min(min_val, val) */
	minsd %xmm1, %xmm0
.endm

spark_flattening:
	/* Prologue: save callee-saved %rbx */
	push %rbx

	/* Load constants into XMM registers */
	movsd .Lconst_1e99(%rip), %xmm8
	movsd .Lconst_10(%rip), %xmm9
	movsd .Lconst_8_5(%rip), %xmm10
	movsd .Lconst_0(%rip), %xmm11
	movsd .Lconst_1(%rip), %xmm12
	movsd .Lconst_2(%rip), %xmm13
	movsd .Lconst_1_5(%rip), %xmm14
	movsd .Lconst_abs_mask(%rip), %xmm15

	/* %rdi = n, %rsi = q, %rdx = flat */
	mov %rsi, %r8		/* q */
	add $168, %r8		/* q + 168 (since cell base = q + (j+3)*56 = q + 168 + j*56) */

	xor %rcx, %rcx		/* i = 0 */

.Louter_loop:
	cmp %rcx, %rdi
	jge .Louter_done

	/* min_val = 1.0 */
	movsd %xmm12, %xmm0

	/* j = i-1 */
	mov %rcx, %rbx
	sub $1, %rbx
	COMPUTE_VAL %rbx

	/* j = i */
	mov %rcx, %rbx
	COMPUTE_VAL %rbx

	/* j = i+1 */
	mov %rcx, %rbx
	add $1, %rbx
	COMPUTE_VAL %rbx

	/* store flat[i] = min_val */
	movsd %xmm0, (%rdx, %rcx, 8)

	inc %rcx
	jmp .Louter_loop

.Louter_done:
	pop %rbx
	ret

.size spark_flattening, .-spark_flattening
