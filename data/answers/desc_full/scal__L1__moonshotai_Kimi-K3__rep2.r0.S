/* void scal(long n, double a, double *x)
 *
 * System V calling convention:
 *   rdi = n, xmm0 = a, rsi = x
 *
 * Computes x[i] = a * x[i] for i in [0, n).
 * Uses AVX: processes 4 doubles per iteration, scalar loop for the tail.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [a, a, a, a]

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to multiple of 4

	xorl	%ecx, %ecx			# rcx = i = 0
	cmpq	%rax, %rcx
	jae	.Ltail_check

	# Main vector loop: 4 doubles per iteration
.Lloop4:
	vmovupd	(%rsi,%rcx,8), %ymm2		# load x[i..i+3]
	vmulpd	%ymm1, %ymm2, %ymm2		# multiply by a
	vmovupd	%ymm2, (%rsi,%rcx,8)		# store back
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lloop4

.Ltail_check:
	cmpq	%rdi, %rcx
	jae	.Ldone

	# Remainder loop: at most 3 elements
.Ltail:
	vmovsd	(%rsi,%rcx,8), %xmm2		# load x[i]
	vmulsd	%xmm0, %xmm2, %xmm2		# multiply by a
	vmovsd	%xmm2, (%rsi,%rcx,8)		# store back
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper				# clear upper YMM state before returning
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
