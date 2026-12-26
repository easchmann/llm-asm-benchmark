/* double nrm2(long n, const double *x)
 * Computes the Euclidean 2‑norm of a double vector.
 * x86‑64, System V ABI, GNU assembler, AT&T syntax.
 * Uses AVX (256‑bit) for the vector loop, scalar for the tail. */
	.section .text
	.globl nrm2
	.type nrm2, @function
	.align 16
nrm2:
	/* rdi = n, rsi = x */
	vxorpd		%ymm0, %ymm0, %ymm0		# vector accumulator = 0

	mov		%rdi, %rax			# rax = n
	andq		$-4, %rax			# rax = n & -4  (multiple of 4)
	test		%rax, %rax
	jz		1f				# skip vector loop if n < 4

	xor		%rcx, %rcx			# rcx = element index i = 0
0:	/* vector loop: process 4 doubles per iteration */
	vmovupd		(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd		%ymm1, %ymm1, %ymm1		# square each element
	vaddpd		%ymm1, %ymm0, %ymm0		# accumulate
	addq		$4, %rcx			# i += 4
	cmp		%rax, %rcx
	jb		0b				# while i < n_vec

1:	/* reduce the 4 lanes of ymm0 to a single double in xmm0 */
	vextractf128	$1, %ymm0, %xmm1		# xmm1 = upper 128 bits (lanes 2,3)
	vaddpd		%xmm1, %xmm0, %xmm0		# xmm0 = lanes 0+2, 1+3
	vhaddpd		%xmm0, %xmm0, %xmm0		# xmm0 = [sum, sum] (both lanes hold total)

	/* scalar tail loop for the remaining (n % 4) elements */
	mov		%rdi, %rcx			# rcx = n
	sub		%rax, %rcx			# rcx = n - n_vec  (0..3)
	jz		3f				# no tail

	mov		%rax, %rdx			# rdx = start index of tail
2:	vmovsd		(%rsi,%rdx,8), %xmm1		# load x[rdx]
	vmulsd		%xmm1, %xmm1, %xmm1		# square
	vaddsd		%xmm1, %xmm0, %xmm0		# accumulate into low lane
	inc		%rdx
	dec		%rcx
	jnz		2b

3:	vsqrtsd		%xmm0, %xmm0, %xmm0		# sqrt of low lane
	vzeroupper				# avoid AVX→SSE penalty
	ret

	.size nrm2, .-nrm2
