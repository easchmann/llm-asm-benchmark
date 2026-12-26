/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   n    : rdi
 *   x    : rsi
 *   y    : rdx
 *   return value (double) : xmm0
 *
 * Uses AVX (256-bit, 4 doubles per iteration), no FMA, no AVX-512.
 * Only caller-saved registers are clobbered; no stack frame is set up.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	xorl	%ecx, %ecx		# i = 0
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator = {0,0,0,0}
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4: end index of vector part

/* --- vector loop: process 4 doubles per iteration --- */
	.p2align 4
.Lvec_loop:
	cmpq	%rax, %rcx		# while (i < n & -4)
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3] (unaligned safe)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate four partial sums
	addq	$4, %rcx
	jmp	.Lvec_loop

/* --- horizontal reduction: sum the 4 lanes of ymm0 into xmm0[0] --- */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# lane0+lane2, lane1+lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[0] = xmm0[1]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0[0] = total so far

/* --- scalar tail: remaining n % 4 elements --- */
	.p2align 4
.Lscalar_loop:
	cmpq	%rdi, %rcx		# while (i < n)
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0	# s += product
	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper			# avoid SSE<->AVX transition penalty;
					# low 128 bits of xmm0 are preserved
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
