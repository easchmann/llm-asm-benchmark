/*
 * void scal(long n, double a, double *x);
 *
 * x86-64, System V ABI (Linux), GNU as / AT&T syntax.
 *   %rdi = n,  %xmm0 = a,  %rsi = x
 *
 * SIMD kernel: 4 doubles per AVX2 pass (32 bytes), then a 2-wide
 * (16 byte) and a 1-wide (8 byte) tail step.  Every access uses the
 * byte offset %rax from the base pointer %rsi and stays within
 * [x, x + n) -- no load or store ever crosses the end of the array.
 * Only caller-saved registers are used, so there is no stack frame.
 *
 * Fix vs. the plan: the tail's single element is handled as
 * load / vmulsd (register-register) / store instead of a vmulsd with
 * a bare memory operand, which gas rejected with "operand size
 * mismatch".  Also, %xmm3 is built with vmovddup so both lanes of the
 * 128-bit tail multiply see the value of a (the upper lane of %xmm0
 * is not part of the ABI argument).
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

	.p2align 4
.Lvloop:
	vmovupd	(%rsi,%rax), %ymm1	# unaligned 4-wide load
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax)	# in-place store
	addq	$32, %rax
	decq	%r8
	jnz	.Lvloop

.Ltail:
	testb	$2, %r9b		# 2 leftover elements?
	jz	.Lscalar
	vmovupd	(%rsi,%rax), %xmm1	# 2 remaining doubles
	vmulpd	%xmm3, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi,%rax)
	addq	$16, %rax

.Lscalar:
	testb	$1, %r9b		# 1 leftover element?
	jz	.Ldone
	vmovsd	(%rsi,%rax), %xmm1	# last double
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rax)

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
