# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# Builds with: gcc -c dot.S   (GNU as, AT&T syntax)

	.text
	.globl dot
	.type  dot, @function
dot:
	# rax = n & -4  (largest multiple of 4 <= n)
	movq	%rdi, %rax
	andq	$-4, %rax

	# clear vector accumulator
	vxorpd	%ymm0, %ymm0, %ymm0

	# ---------- vector loop: i = 0 .. rax-1, step 4 ----------
	xorl	%ecx, %ecx
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmovupd	(%rdx,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvec

	# ---------- horizontal reduction of ymm0 ----------
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm0, %xmm1, %xmm1	# pair upper lanes into lower lanes
	vhaddpd	%xmm1, %xmm1, %xmm0	# xmm0[0] = sum of all four lanes

	# ---------- scalar loop: i = rax .. n-1 ----------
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
	.size	dot, .-dot
