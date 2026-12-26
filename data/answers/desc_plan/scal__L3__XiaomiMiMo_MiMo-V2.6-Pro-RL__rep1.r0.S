/*
 * void scal(long n, double a, double *x);
 *
 * x86-64, System V ABI (Linux), GNU as / AT&T syntax.
 *   %rdi = n,  %xmm0 = a,  %rsi = x
 *
 * SIMD kernel: 4 doubles per AVX2 pass (32 bytes), then a 2-wide
 * (16 byte) and a 1-wide (8 byte) tail step.  Only caller-saved
 * registers are touched, so there is no stack frame.
 *
 * Note: the plan kept `a` as a plain scalar in %xmm3 and used a
 * 128-bit vmulpd in the tail; that would have multiplied the *second*
 * element by undefined bits (the upper lane of %xmm0 is not part of
 * the argument).  Fixed below with vmovddup, so %xmm3 = [a, a].
 */

	.text
	.globl scal
	.type scal, @function

scal:
	vmovddup	%xmm0, %xmm3		# %xmm3 = [a, a]
	vbroadcastsd	%xmm3, %ymm0		# %ymm0 = [a, a, a, a]

	movq	%rdi, %r8
	shrq	$2, %r8			# %r8 = n / 4  (4-element blocks)
	movq	%rdi, %r9
	andq	$3, %r9			# %r9 = n % 4  (remainder)

	xorl	%eax, %eax		# byte offset from x

	testq	%r8, %r8
	jz	.Ltail

	.align 16
.Lvloop:
	vmovupd	(%rsi,%rax), %ymm1	# unaligned 4-wide load
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax)	# in-place store
	addq	$32, %rax
	decq	%r8
	jnz	.Lvloop

.Ltail:
	testb	$2, %r9b
	jz	.Lscalar
	vmovupd	(%rsi,%rax), %xmm1	# 2 remaining doubles
	vmulpd	%xmm3, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi,%rax)
	addq	$16, %rax

.Lscalar:
	testb	$1, %r9b
	jz	.Ldone
	vmulsd	%xmm3, (%rsi,%rax), %xmm1	# last double
	vmovsd	%xmm1, (%rsi,%rax)

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
