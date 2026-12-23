	.text
	.globl axpy
	.type axpy, @function
axpy:
	# System V calling convention:
	# rdi = n, rsi = x, rdx = y, xmm0 = a

	# Save original n in r8 (callee-saved, but we'll restore it... actually it's caller-saved in SysV for x86-64? No, r8-r11 are caller-saved.
	# Wait: In System V AMD64 ABI, r8-r11 are caller-saved (scratch). So we can use them freely.
	# Actually let me recheck: The caller-saved registers are: rax, rcx, rdx, rsi, rdi, r8-r11.
	# So r8 is caller-saved, we can use it.

	movq	%rdi, %r8		# r8 = n
	movq	%rdi, %rcx		# rcx = index, starts at 0

	# Round n down to multiple of 4 for vector loop
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3, count of elements to process in vector loop

	# If n >= 4, run vector loop; otherwise skip to scalar
	cmpq	$4, %rax
	jb	Lscalar_start		# if rax < 4, skip vector loop

	# Broadcast a to all 4 lanes
	vbroadcastsd	%xmm0, %ymm0

	# Vector loop: process 4 doubles at a time
	# rcx is the index (0, 4, 8, ...), rax is the count
	# We loop while rcx < rax
Lvector_loop:
	# Load x[rcx..rcx+3]
	vmovupd	(%rsi,%rcx,8), %ymm1
	# Multiply by a
	vmulpd	%ymm0, %ymm1, %ymm1
	# Load y[rcx..rcx+3]
	vmovupd	(%rdx,%rcx,8), %ymm2
	# Add
	vaddpd	%ymm1, %ymm2, %ymm2
	# Store to y[rcx..rcx+3]
	vmovupd	%ymm2, (%rdx,%rcx,8)

	# Increment index by 4
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	Lvector_loop

Lscalar_start:
	# Scalar part: process remaining elements from rcx to n-1
	# rcx is currently at rax (which is n & ~3), or 0 if n < 4
	# We need to process while rcx < r8 (n)

	cmpq	%r8, %rcx
	je	Lend			# if rcx == n, done

Lscalar_loop:
	# Load x[rcx]
	vmovsd	(%rsi,%rcx,8), %xmm1
	# Multiply by a (use scalar multiply, xmm0 has a in low lane)
	vmulsd	%xmm0, %xmm1, %xmm1
	# Load y[rcx]
	vmovsd	(%rdx,%rcx,8), %xmm2
	# Add
	vaddsd	%xmm1, %xmm2, %xmm2
	# Store to y[rcx]
	vmovsd	%xmm2, (%rdx,%rcx,8)

	# Increment index by 1
	addq	$1, %rcx
	cmpq	%r8, %rcx
	jl	Lscalar_loop

Lend:
	vzeroupper
	ret

	.size axpy, .-axpy
