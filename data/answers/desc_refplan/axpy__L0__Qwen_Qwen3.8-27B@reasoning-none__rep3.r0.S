	.text
	.globl axpy
	.type axpy, @function
axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a
	# System V: caller-saved regs, no stack needed.

	# Broadcast a to all 4 lanes of ymm0
	vbroadcastsd	%xmm0, %ymm0

	# rax = n & -4  (floor to multiple of 4)
	movq	%rdi, %rax
	andq	$-4, %rax

	movq	$0, %rcx

.Lvec_loop:
	cmpq	%rax, %rcx
	je	.Lvec_done
	# i = rcx, offset = 8*i = 8*rcx
	movq	%rcx, %rax
	shlq	$3, %rax
	vmovupd	16(%rsi,%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	16(%rdx,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, 16(%rdx,%rax)
	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Scalar remainder: rcx .. n-1
	cmpq	%rcx, %rdi
	je	.Lend

.Lscalar_loop:
	movq	%rcx, %rax
	shlq	$3, %rax
	vmulsd	8(%rsi,%rax), %xmm0, %xmm1
	vaddsd	8(%rdx,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, 8(%rdx,%rax)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Lend:
	vzeroupper
	ret
	.size axpy, .-axpy
