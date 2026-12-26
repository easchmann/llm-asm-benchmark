# double nrm2(long n, const double *x)
# Euclidean norm: sqrt(sum_i x[i]^2)
# x86-64 System V AMD64, GNU as, AT&T syntax
#
# Arguments:
#   %rdi = n (long)
#   %rsi = x (const double *)
# Return:
#   %xmm0 = ||x||_2
#
# Uses AVX (no AVX-512, no FMA). No calls, no stack frame, no callee-saved
# registers touched.

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# --- Phase A: zero the four vector accumulators, i = 0 ---
	vxorpd	%ymm0, %ymm0, %ymm0	# acc0
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1
	vxorpd	%ymm2, %ymm2, %ymm2	# acc2
	vxorpd	%ymm3, %ymm3, %ymm3	# acc3
	xorl	%eax, %eax		# i = 0

	# --- Phase B: main loop, 16 elements per iteration ---
	leaq	-16(%rdi), %rcx		# bound = n - 16
	cmpq	%rcx, %rax
	jg	.Lvec4			# skip if i > n - 16 (handles n < 16)
	.p2align 4
.Lloop16:
	vmovupd	0(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%rcx, %rax
	jle	.Lloop16		# repeat while i <= n - 16

	# --- Phase C: 4 elements per iteration, into acc0 ---
.Lvec4:
	leaq	-4(%rdi), %rdx		# bound = n - 4
	cmpq	%rdx, %rax
	jg	.Lreduce		# skip if i > n - 4 (handles n < 4)
	.p2align 4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rdx, %rax
	jle	.Lloop4			# repeat while i <= n - 4

	# --- Phase D: horizontal reduction of ymm0..ymm3 into xmm0 ---
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0	# acc0 += acc1
	vaddpd	%ymm3, %ymm2, %ymm2	# acc2 += acc3
	vaddpd	%ymm2, %ymm0, %ymm0	# acc0 += acc2
	vextractf128	$1, %ymm0, %xmm2	# high 128 bits
	vaddpd	%xmm2, %xmm0, %xmm0	# lanes: s0+s2, s1+s3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high
	vaddsd	%xmm1, %xmm0, %xmm0	# low double = total

	# --- Phase E: scalar tail, 0..3 remaining elements ---
	cmpq	%rdi, %rax
	jge	.Ldone			# skip if i >= n
	.p2align 4
.Ltail:
	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltail			# repeat while i < n

	# --- Phase F: sqrt and return (result already in %xmm0) ---
.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
