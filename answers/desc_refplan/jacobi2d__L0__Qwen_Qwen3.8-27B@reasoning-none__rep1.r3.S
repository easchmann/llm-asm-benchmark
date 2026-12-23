	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	.section .rodata
.LLC0:
	.quad	0x3fc999999999999a	# 0.2 in double
	.size	.LLC0, 8
	.section .text

jacobi2d:
	pushq	%rbx
	pushq	%r12

	vmovsd	.LLC0, %xmm0
	vbroadcastsd	%xmm0, %ymm15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# rdi = 2 * tsteps (number of half-steps)
	leaq	(%rdi,%rdi), %rdi

	# Save 8*n in a register for row advancement
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r12		# r12 = 8*n (callee-saved)

.L_outer:
	cmpq	$0, %rdi
	jle	.L_done

	# Setup row pointers for i = 1
	# rsi = n, r12 = 8*n
	leaq	(%rdx,%r12), %r10		# r10 = src row 1
	movq	%rdx, %rbx			# rbx = src row 0
	leaq	(%rdx,%r12,2), %r13	# r13 = src row 2
	leaq	(%rcx,%r12), %r11		# r11 = dest row 1

	# r8 = i (row index, starts at 1)
	movq	$1, %r8
	# End for i: i < n-1, so i <= n-2
	# Let's compute n-1 for comparison
	movq	%rsi, %rax
	subq	$1, %rax
	movq	%rax, %r14			# r14 = n-1

.L_row_loop:
	cmpq	%r14, %r8
	jge	.L_swap

	# Vector part: j from 1 while j + 3 <= n-2
	# i.e., j <= n-5, so j < n-4
	# Compute vector end: if n >= 5, vec_end = n - 4, else 0
	movq	%rsi, %rax
	cmpq	$5, %rax
	jb	.L_scalar_only

	subq	$4, %rax
	movq	%rax, %r14		# r14 = n-4 for vector loop end

	# r9 = j, start at 1
	movq	$1, %r9

.L_vec_loop:
	cmpq	%r14, %r9
	jge	.L_scalar_done

	# r9 = j
	movq	%r9, %rax
	shlq	$3, %rax		# rax = 8*j

	# Load src row i-1, cols j..j+3
	vmovupd	(%rbx,%rax), %ymm0
	# Load src row i+1, cols j..j+3
	vmovupd	(%r13,%rax), %ymm1
	# Load src row i, cols j..j+3
	vmovupd	(%r10,%rax), %ymm2
	# Load src row i, cols j-1..j+2
	vmovupd	-8(%r10,%rax), %ymm3
	# Load src row i, cols j+1..j+4
	vmovupd	8(%r10,%rax), %ymm4

	# Sum in order: centre + left + right + down + up
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2

	# Multiply by 0.2
	vmulpd	%ymm15, %ymm2, %ymm2

	# Store to dest row i, cols j..j+3
	vmovupd	%ymm2, (%r11,%rax)

	addq	$4, %r9
	jmp	.L_vec_loop

.L_scalar_only:
	# No vector part, start scalar at j=1
	movq	$1, %r9

.L_scalar_done:
	# Continue to scalar part if needed
	# r9 is the current j (either after vector part or 1)
	# Scalar loop: while j < n-1
	# r14 still holds n-4 from before? No, let's recompute
	movq	%rsi, %rax
	subq	$1, %rax		# rax = n-1

.L_scalar_loop:
	cmpq	%rax, %r9
	jge	.L_next_row

	# r9 = j
	movq	%r9, %rax
	shlq	$3, %rax		# rax = 8*j

	# centre: src row i, col j
	vmovsd	(%r10,%rax), %xmm0
	# left: src row i, col j-1
	vaddsd	-8(%r10,%rax), %xmm0, %xmm0
	# right: src row i, col j+1
	vaddsd	8(%r10,%rax), %xmm0, %xmm0
	# up: src row i-1, col j
	vaddsd	(%rbx,%rax), %xmm0, %xmm0
	# down: src row i+1, col j
	vaddsd	(%r13,%rax), %xmm0, %xmm0

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$1, %r9
	jmp	.L_scalar_loop

.L_next_row:
	# Advance row pointers by 8*n
	addq	%r12, %r10
	addq	%r12, %rbx
	addq	%r12, %r13
	addq	%r12, %r11

	# Increment i
	addq	$1, %r8
	jmp	.L_row_loop

.L_swap:
	xchgq	%rdx, %rcx
	decq	%rdi
	jmp	.L_outer

.L_done:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
