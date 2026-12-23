	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   %rdi = n, %xmm0 = a, %rsi = x
# Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
# Main loop: 4 doubles per iteration using AVX2 (ymm).
# Tail: remaining 0-3 elements with scalar AVX-encoded ops.

scal:
	movq	%rdi, %rcx		# %rcx = n
	andq	$-4, %rcx		# %rcx = n4 = n rounded down to multiple of 4
	vbroadcastsd %xmm0, %ymm0	# all 4 lanes of %ymm0 = a
	xorq	%rax, %rax		# i = 0

	cmpq	%rcx, %rax		# if n4 == 0 (n < 4), skip vector loop
	jae	.Ltail_start

.Lvec_loop:
	vmovupd	(%rsi,%rax,8), %ymm1	# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# multiply by a
	vmovupd	%ymm1, (%rsi,%rax,8)	# store back
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvec_loop

.Ltail_start:				# %rax == n4; n - n4 elements remain (0..3)
	cmpq	%rdi, %rax
	jae	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi,%rax,8), %xmm1	# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# multiply by a
	vmovsd	%xmm1, (%rsi,%rax,8)	# store back
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
