/*
 * scal:  x[i] = a * x[i],  i = 0 .. n-1   (in place)
 *
 * System V AMD64 (Linux):
 *   n : long      -> rdi
 *   a : double    -> xmm0
 *   x : double*   -> rsi
 *
 * GNU assembler, AT&T syntax.  Uses SSE2 / AVX / AVX2 only.
 */

	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	testq	%rdi, %rdi		# n <= 0  -> nothing to do
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm1	# ymm1 = [a a a a]

	movq	%rsi, %rdx		# running pointer
	movq	%rdi, %rcx		# remaining count

	# -----------------------------------------------------------
	# Fast path: if there are at least 4 elements left, first
	# consume up to 3 scalar elements so that the pointer becomes
	# 32-byte aligned, then run the 256-bit loop with aligned
	# accesses.
	# -----------------------------------------------------------
	cmpq	$4, %rcx
	jl	.Ltail

	movq	%rdx, %rax
	shrq	$3, %rax
	andl	$3, %eax		# elements to consume for alignment
	je	.Lalign_done

.Lalign:
	vmulsd	(%rdx), %xmm0, %xmm2	# x[i] = a * x[i]
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	decl	%eax
	jnz	.Lalign

.Lalign_done:
	cmpq	$4, %rcx		# safety: enough for one vector?
	jl	.Ltail

	# -----------------------------------------------------------
	# Vector loop: 4 doubles (256 bits) per iteration.
	# -----------------------------------------------------------
.Lvec:
	vmovapd	(%rdx), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovapd	%ymm2, (%rdx)
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lvec

	# -----------------------------------------------------------
	# Scalar tail: the remaining rcx elements (0 .. 3, or < 4
	# if the whole array was short).
	# -----------------------------------------------------------
.Ltail:
	testq	%rcx, %rcx
	jle	.Ldone

.Ltail_loop:
	vmulsd	(%rdx), %xmm0, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
