# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0

	.text
	.globl dot
dot:
	# rax = n & -4  (largest multiple of 4 not exceeding n)
	movq	%rdi, %rax
	andq	$-4, %rax

	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator = 0.0 (4 lanes)

	# vector loop: i = 0, 4, 8, ... while i < rax
	xorl	%ecx, %ecx			# i = 0
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce

	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lvec

.Lreduce:
	# fold the four lanes of ymm0 into the low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd		%xmm1, %xmm0, %xmm0	# xmm0 = lane0+lane2, lane1+lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 = high lane
	vaddsd		%xmm1, %xmm0, %xmm0	# xmm0 = scalar sum

	# scalar loop for the remaining n & 3 elements
	movq	%rdi, %rcx			# rcx = n
	andq	$3, %rcx
	addq	%rax, %rcx			# rcx = first tail index
.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone

	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
