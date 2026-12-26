	.text
	.globl axpy
	.type axpy, @function
axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a
	# Round n down to multiple of 4 for vector loop
	movq	%rdi, %rcx		# rcx = n (index)
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3, end of vector part

	# If n >= 4, run vector loop; otherwise skip to scalar
	cmpq	$4, %rax
	jb	Lvector_done

	# Broadcast a to all 4 lanes
	vbroadcastsd	%xmm0, %ymm0

	# Vector loop: process 4 doubles at a time
	# i is in rcx, we go while rcx < rax, step 4
	# But rax is the count (n & ~3), and we use rcx as index
	# Actually, let me use rcx as the offset/count

Lvector_loop:
	# Load x[i..i+3]
	vmovupd	32(%rsi,%rcx,8), %ymm1
	# Multiply by a
	vmulpd	%ymm0, %ymm1, %ymm1
	# Load y[i..i+3]
	vmovupd	32(%rdx,%rcx,8), %ymm2
	# Add
	vaddpd	%ymm2, %ymm1, %ymm1
	# Store to y[i..i+3]
	vmovupd	%ymm1, 32(%rdx,%rcx,8)

	# Increment index by 4
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	Lvector_loop

Lvector_done:
	# Scalar part: process remaining elements
	# rcx is now at the end of the vector part (which is n & ~3)
	# We need to process from rcx to n (original n in rdi)

	# Check if there are remaining elements
	cmpq	%rdi, %rcx
	je	Lend

Lscalar_loop:
	# Load x[i]
	vmovsd	(%rsi,%rcx,8), %xmm1
	# Multiply by a (use scalar multiply, xmm0 has a in low lane)
	vmulsd	%xmm0, %xmm1, %xmm1
	# Load y[i]
	vmovsd	(%rdx,%rcx,8), %xmm2
	# Add
	vaddsd	%xmm2, %xmm1, %xmm1
	# Store to y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)

	# Increment index by 1
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	Lscalar_loop

Lend:
	vzeroupper
	ret

	.size axpy, .-axpy
