	.globl scal
	.text
	.type scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	# Save n and compute vector limit
	movq	%rdi, %rcx        # rcx = n (save for later)
	movq	%rdi, %rax
	andq	$-4, %rax          # rax = n & ~3 (end of vector part)

	# Broadcast a to ymm0
	vbroadcastsd	%xmm0, %ymm0

	# Vector loop: i from 0 while i < rax, step 4
	# Use rdi as index counter
	movq	$0, %rdi

.Lvec_loop:
	cmpq	%rax, %rdi
	jge	.Lvec_done

	# Address = x + rdi * 8
	lea	(%rsi, %rdi, 8), %rdx
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)

	addq	$4, %rdi
	jmp	.Lvec_loop

.Lvec_done:
	# Scalar tail: from rdi to rcx-1
	cmpq	%rcx, %rdi
	jge	.Ldone

.Lscal_loop:
	cmpq	%rcx, %rdi
	jge	.Ldone

	lea	(%rsi, %rdi, 8), %rdx
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

	addq	$1, %rdi
	jmp	.Lscal_loop

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
