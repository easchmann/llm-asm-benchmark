	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#
#   System V AMD64:  rdi = n, rsi = x, rdx = y, result in xmm0
#
dot:
	# Zero the accumulators so every path starts from a known state.
	vxorpd	%ymm0, %ymm0, %ymm0		# acc A (4 doubles)
	vxorpd	%ymm1, %ymm1, %ymm1		# acc B (4 doubles)
	vxorpd	%ymm2, %ymm2, %ymm2		# acc C (4 doubles)
	vxorpd	%ymm3, %ymm3, %ymm3		# acc D (4 doubles)

	# ---- main loop: 16 elements (2 x 4 ymm blocks) per iteration ----
	movq	%rdi, %rcx
	shrq	$4, %rcx			# rcx = n / 16
	je	.Lblock4

.Lloop16:
	vmovupd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm4
	vmovupd	32(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm4
	vmovupd	64(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm4
	vmovupd	96(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rcx
	jnz	.Lloop16

	# ---- leftover 4-element blocks (0..3 of them) ----
.Lblock4:
	movq	%rdi, %rcx
	andq	$15, %rcx			# rcx = n % 16
	shrq	$2, %rcx			# rcx = (n % 16) / 4
	je	.Lreduce

.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lloop4

	# ---- combine the four vector accumulators ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# horizontal sum of ymm0 -> xmm0[0]
	vextractf128	$1, %ymm0, %xmm5
	vaddpd	%xmm5, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0		# xmm0[0] = sum of all 4 lanes

	# ---- scalar tail: n % 3 elements (0..3) ----
	movq	%rdi, %rcx
	andl	$3, %ecx
	je	.Ldone

.Lloop1:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lloop1

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
