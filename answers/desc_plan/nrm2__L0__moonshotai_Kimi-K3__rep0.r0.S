# double nrm2(long n, const double *x)
# System V AMD64: rdi = n, rsi = x; result returned in xmm0.
# Leaf function: no stack use, no callee-saved registers touched.
# Computes s = sum(x[i]^2), returns sqrt(s), using 256-bit AVX.

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# Zero four independent accumulators (avoids vaddpd latency chain).
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%eax, %eax		# i = 0 (64-bit element index)

	movq	%rdi, %rcx
	andq	$-16, %rcx		# rcx = n & -16 : main-loop bound
	movq	%rdi, %rdx
	andq	$-4, %rdx		# rdx = n & -4  : 4-wide-loop bound
					# invariant: 0 <= rcx <= rdx <= n

# ---- Main loop: 16 doubles (four ymm groups) per iteration ----
	cmpq	%rcx, %rax
	jge	.Ltail4_check
.Lmain:
	vmovupd	(%rsi,%rax,8), %ymm4	# x[i+ 0 .. i+ 3]
	vmovupd	32(%rsi,%rax,8), %ymm5	# x[i+ 4 .. i+ 7]
	vmovupd	64(%rsi,%rax,8), %ymm6	# x[i+ 8 .. i+11]
	vmovupd	96(%rsi,%rax,8), %ymm7	# x[i+12 .. i+15]
	vmulpd	%ymm4, %ymm4, %ymm4	# square each lane
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0	# accumulate into 4 chains
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%rcx, %rax
	jl	.Lmain

# ---- 4-wide tail: covers [rcx, rdx), a multiple of 4, at most 12 ----
.Ltail4_check:
	cmpq	%rdx, %rax
	jge	.Lreduce
.Ltail4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rdx, %rax
	jl	.Ltail4

# ---- Horizontal reduction of ymm0..ymm3 into xmm0[63:0] ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0	# 4 accumulators -> 1
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1	# fold 256 -> 128
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[low] = xmm0[high]
	vaddsd	%xmm1, %xmm0, %xmm0	# fold 128 -> scalar in xmm0[63:0]

# ---- Scalar tail: covers [rdx, n), i.e. n mod 4 elements (0..3) ----
	cmpq	%rdi, %rax
	jge	.Lsqrt
.Lscalar:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lscalar

# ---- Result ----
.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# xmm0 = sqrt(sum of squares)
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
