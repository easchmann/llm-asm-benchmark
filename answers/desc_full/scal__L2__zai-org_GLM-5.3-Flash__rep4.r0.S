# void scal(long n, double a, double *x)
# x[i] *= a for i = 0..n-1
#
# System V AMD64 ABI:
#   rdi  = n     (long)
#   xmm0 = a     (double)
#   rsi  = x     (double *)
#
# Strategy:
#   - loop over 4 doubles at a time using AVX (256-bit vmulpd)
#   - handle the remaining n % 4 elements with a 128-bit vmulpd (2 at a time)
#     and finally a scalar vmulsd (1 at a time)

	.text
	.globl	scal
	.type	scal, @function
scal:
	# Broadcast the scalar a into every 64-bit lane of ymm0
	# (the low 64-bit lane of ymm0 also contains a, which we
	#  reuse later as an xmm operand for the scalar/tail path).
	vbroadcastsd	%xmm0, %ymm0

	movq	%rdi, %rax		# copy n
	movq	%rdi, %rdx		# copy n
	shrq	$2, %rax		# number of complete 4-element blocks
	andl	$3, %edx		# remaining elements (n % 4)

	testq	%rax, %rax
	je	.Lrem

	# ---- main loop: 4 doubles per iteration ----
.Lvec_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = x[4i..4i+3] * a
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rax
	jne	.Lvec_loop

	# ---- tail: 0..3 elements remaining ----
.Lrem:
	testl	%edx, %edx
	je	.Ldone

	testb	$2, %dl
	je	.Lcheck_one
	# at least 2 elements left: do 2 with xmm
	vmovupd	(%rsi), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi

.Lcheck_one:
	testb	$1, %dl
	je	.Ldone
	# exactly 1 element left: scalar multiply
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)

.Ldone:
	vzeroupper
	ret
.Lsize_scal:
	.size	scal, .Lsize_scal - scal

	.section .note.GNU-stack,"",@progbits
