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
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vmovsd	.LLC0, %xmm0
	vbroadcastsd	%xmm0, %ymm15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# rdi = 2 * tsteps (number of half-steps)
	leaq	(%rdi,%rdi), %rdi

	# rsi = n
	# r15 = 8*n for row advancement
	movq	%rsi, %r15
	shlq	$3, %r15		# r15 = 8*n

	# r14 = n - 1 (end of interior row/col index, exclusive)
	leaq	-1(%rsi), %r14	# r14 = n-1

	# r13 = n - 4 (end of vector part, exclusive for j)
	# Only valid if n >= 5; otherwise vector part is skipped
	leaq	-4(%rsi), %r13	# r13 = n-4

.L_outer:
	cmpq	$0, %rdi
	jle	.L_done

	# Setup row pointers for i = 1
	# rbx = src row 0
	movq	%rdx, %rbx
	# r10 = src row 1
	leaq	(%rdx,%r15), %r10
	# r12 = src row 2
	leaq	(%rdx,%r15,2), %r12
	# r11 = dest row 1
	leaq	(%rcx,%r15), %r11

	# r8 = i, starts at 1
	movq	$1, %r8

.L_row_loop:
	cmpq	%r14, %r8		# i < n-1?
	jge	.L_swap

	# Vector part: j from 1 while j + 4 <= n - 2 (i.e., j <= n - 6)
	# Only if n >= 6 (i.e., n-6 >= 1)
	cmpq	$6, %rsi
	jl	.L_scalar_start

	# r9 = j, starts at 1
	movq	$1, %r9

.L_vec_loop:
	# Continue while j <= n - 6, i.e., j + 6 <= n
	# We can check: (n - j) >= 6
	movq	%rsi, %rax
	subq	%r9, %rax		# rax = n - j
	cmpq	$6, %rax
	jl	.L_scalar_start	# if n - j < 6, stop vector

	# rax = 8*j
	leaq	(%r9,%r9), %rax
	shlq	$2, %rax		# rax = 8*j

	# Load src row i-1, cols j..j+3
	vmovupd	(%rbx,%rax), %ymm0
	# Load src row i+1, cols j..j+3
	vmovupd	(%r12,%rax), %ymm1
	# Load src row i, cols j..j+3 (centre)
	vmovupd	(%r10,%rax), %ymm2
	# Load src row i, cols j-1..j+2 (left)
	vmovupd	-8(%r10,%rax), %ymm3
	# Load src row i, cols j+1..j+4 (right)
	vmovupd	8(%r10,%rax), %ymm4

	# Sum in order: centre + left + right + down (i+1) + up (i-1)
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

.L_scalar_start:
	# r9 = current j (either 1 if no vector part, or after vector part)
	# If vector part was skipped or not started, r9 should be 1
	cmpq	$1, %r9
	jl	.L_scalar_loop

	movq	$1, %r9

.L_scalar_loop:
	cmpq	%r14, %r9		# j < n-1?
	jge	.L_next_row

	# rax = 8*j
	leaq	(%r9,%r9), %rax
	shlq	$2, %rax		# rax = 8*j

	# centre: src row i, col j
	vmovsd	(%r10,%rax), %xmm0
	# left: src row i, col j-1
	vaddsd	-8(%r10,%rax), %xmm0, %xmm0
	# right: src row i, col j+1
	vaddsd	8(%r10,%rax), %xmm0, %xmm0
	# down: src row i+1, col j
	vaddsd	(%r12,%rax), %xmm0, %xmm0
	# up: src row i-1, col j
	vaddsd	(%rbx,%rax), %xmm0, %xmm0

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$1, %r9
	jmp	.L_scalar_loop

.L_next_row:
	# Advance row pointers by 8*n
	addq	%r15, %r10
	addq	%r15, %rbx
	addq	%r15, %r12
	addq	%r15, %r11

	# Increment i
	addq	$1, %r8
	jmp	.L_row_loop

.L_swap:
	xchgq	%rdx, %rcx
	decq	%rdi
	jmp	.L_outer

.L_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
