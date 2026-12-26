	.text
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   n  -> %rdi
#   x  -> %rsi
#   ret-> %xmm0   ( sqrt( sum_i x[i]*x[i] ) )

nrm2:
	vxorpd		%xmm0, %xmm0, %xmm0		# acc0 (zeroes full ymm0)
	vxorpd		%xmm1, %xmm1, %xmm1		# acc1
	vxorpd		%xmm2, %xmm2, %xmm2		# acc2
	vxorpd		%xmm3, %xmm3, %xmm3		# acc3

	xorq		%rax, %rax			# element index
	movq		%rdi, %rcx			# remaining elements

	subq		$16, %rcx			# rcx = remaining - 16
	js		.Lafter16

	.p2align 4
.Lloop16:
	vmovupd		(%rsi,%rax,8), %ymm4
	vmovupd		32(%rsi,%rax,8), %ymm5
	vmovupd		64(%rsi,%rax,8), %ymm6
	vmovupd		96(%rsi,%rax,8), %ymm7

	vmulpd		%ymm4, %ymm4, %ymm4
	vmulpd		%ymm5, %ymm5, %ymm5
	vmulpd		%ymm6, %ymm6, %ymm6
	vmulpd		%ymm7, %ymm7, %ymm7

	vaddpd		%ymm4, %ymm0, %ymm0
	vaddpd		%ymm5, %ymm1, %ymm1
	vaddpd		%ymm6, %ymm2, %ymm2
	vaddpd		%ymm7, %ymm3, %ymm3

	addq		$16, %rax
	subq		$16, %rcx
	jns		.Lloop16

.Lafter16:
	addq		$16, %rcx			# rcx = true remaining count

	cmpq		$4, %rcx
	jl		.Lreduce

	.p2align 4
.Lloop4:
	vmovupd		(%rsi,%rax,8), %ymm4
	vmulpd		%ymm4, %ymm4, %ymm4
	vaddpd		%ymm4, %ymm0, %ymm0
	addq		$4, %rax
	subq		$4, %rcx
	cmpq		$4, %rcx
	jge		.Lloop4

.Lreduce:
	# horizontal reduction of the four ymm accumulators
	vaddpd		%ymm1, %ymm0, %ymm0
	vaddpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0

	testq		%rcx, %rcx
	jle		.Ldone

	.p2align 4
.Lscalar:
	vmovsd		(%rsi,%rax,8), %xmm1
	vmulsd		%xmm1, %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	addq		$1, %rax
	subq		$1, %rcx
	jnz		.Lscalar

.Ldone:
	vsqrtsd		%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
