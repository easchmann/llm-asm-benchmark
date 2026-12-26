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
	jge	.Lvec_done
	# i = rcx, offset = 8*i = 8*rcx
	lea	8(%rcx), %rax       # rax = rcx + 8? No, we want 8*rcx
	# Actually, let me recompute properly:
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = 8 * rcx
	# Load x[i..i+3] from x + 8*i
	vmovupd	(%rsi,%rax), %ymm1
	# Multiply by a
	vmulpd	%ymm0, %ymm1, %ymm1
	# Add y[i..i+3]
	vaddpd	(%rdx,%rax), %ymm1, %ymm1
	# Store result back to y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rax)
	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Scalar remainder: rcx .. n-1
	cmpq	%rcx, %rdi
	jge	.Lend

.Lscalar_loop:
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = 8 * rcx
	# Load x[i], multiply by a (low double of xmm0)
	vmulsd	(%rsi,%rax), %xmm0, %xmm1
	# Add y[i]
	vaddsd	(%rdx,%rax), %xmm1, %xmm1
	# Store y[i]
	vmovsd	%xmm1, (%rdx,%rax)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Lend:
	vzeroupper
	ret
	.size axpy, .-axpy
