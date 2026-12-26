/* scal.S
 *
 *   void scal(long n, double a, double *x);
 *
 * x = a*x, computed in place.
 *
 * System V AMD64 ABI argument mapping:
 *   n -> rdi   (integer class, first integer argument)
 *   a -> xmm0  (SSE class, first SSE argument)
 *   x -> rsi   (integer class, second integer argument)
 *
 * Only caller-saved registers are used (rdi, rsi, xmm0-xmm2, ymm0-ymm1),
 * so there is no stack frame, no pushes and nothing to restore.
 */

	.file	"scal.S"
	.text
	.p2align 4
	.globl	scal
	.type	scal, @function
scal:
	.cfi_startproc

	testq	%rdi, %rdi		# n <= 0 -> nothing to do (n >= 1 in spec)
	jle	.Ldone

	/* Build the multipliers once, outside the loop. */
	vmovddup	%xmm0, %xmm2		# xmm2 = (a, a)
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = (a, a, a, a)

	.p2align 4
.Lloop4:
	cmpq	$4, %rdi		# while (remaining >= 4)
	jl	.Ltail
	vmovupd	(%rsi), %ymm1		# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 *= (a,a,a,a)  (plain multiply,
					#   not FMA: must not add 0.0 and
					#   change -0.0 products)
	vmovupd	%ymm1, (%rsi)		# x[i..i+3] = ymm1
	addq	$32, %rsi
	subq	$4, %rdi
	jmp	.Lloop4

.Ltail:
	cmpq	$2, %rdi		# remaining element count is n mod 4
	jl	.Ltail1			# (0, 1 => skip the 2-wide step)
	vmovupd	(%rsi), %xmm1		# xmm1 = x[i..i+1]
	vmulpd	%xmm2, %xmm1, %xmm1	# xmm1 *= (a,a)
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi
	subq	$2, %rdi

.Ltail1:
	testq	%rdi, %rdi		# exactly zero or one element left
	jle	.Ldone
	vmulsd	(%rsi), %xmm2, %xmm1	# x[i] = a * x[i]  (xmm2 low lane = a)
	vmovsd	%xmm1, (%rsi)

.Ldone:
	vzeroupper
	ret

	.cfi_endproc
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
