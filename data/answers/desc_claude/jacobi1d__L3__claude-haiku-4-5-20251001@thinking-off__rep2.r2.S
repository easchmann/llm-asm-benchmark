	.text
	.globl jacobi1d

	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

jacobi1d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13

	# Save arguments
	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %rbx		# rbx = A
	# rcx already has B

	# If tsteps <= 0 or n <= 2, exit early
	cmp	$1, %r12
	jl	.Lend
	cmp	$3, %r13
	jl	.Lend

	# Main time-stepping loop
.Ltsteps_loop:
	# Update B from A
	# for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	
	mov	$1, %rax		# i = 1
	
.Lupdate_B:
	mov	%r13, %r8
	sub	$1, %r8			# r8 = n - 1 (loop limit)
	cmp	%r8, %rax
	jge	.Lend_update_B
	
	# i-1, i, i+1 indices
	mov	%rax, %r9
	sub	$1, %r9			# i-1
	mov	%rax, %r10		# i
	mov	%rax, %r11
	add	$1, %r11		# i+1
	
	# Load A[i-1], A[i], A[i+1]
	movsd	(%rbx,%r9,8), %xmm0	# A[i-1]
	movsd	(%rbx,%r10,8), %xmm1	# A[i]
	movsd	(%rbx,%r11,8), %xmm2	# A[i+1]
	
	# Sum them
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	
	# Divide by 3.0
	movsd	.LC0(%rip), %xmm3	# Load 3.0
	divsd	%xmm3, %xmm0
	
	# Store in B[i]
	movsd	%xmm0, (%rcx,%r10,8)
	
	inc	%rax
	jmp	.Lupdate_B

.Lend_update_B:
	# Update A from B
	# for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	
	mov	$1, %rax		# i = 1
	
.Lupdate_A:
	mov	%r13, %r8
	sub	$1, %r8			# r8 = n - 1 (loop limit)
	cmp	%r8, %rax
	jge	.Lend_update_A
	
	# i-1, i, i+1 indices
	mov	%rax, %r9
	sub	$1, %r9			# i-1
	mov	%rax, %r10		# i
	mov	%rax, %r11
	add	$1, %r11		# i+1
	
	# Load B[i-1], B[i], B[i+1]
	movsd	(%rcx,%r9,8), %xmm0	# B[i-1]
	movsd	(%rcx,%r10,8), %xmm1	# B[i]
	movsd	(%rcx,%r11,8), %xmm2	# B[i+1]
	
	# Sum them
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	
	# Divide by 3.0
	movsd	.LC0(%rip), %xmm3	# Load 3.0
	divsd	%xmm3, %xmm0
	
	# Store in A[i]
	movsd	%xmm0, (%rbx,%r10,8)
	
	inc	%rax
	jmp	.Lupdate_A

.Lend_update_A:
	# Decrement tsteps and loop
	dec	%r12
	cmp	$0, %r12
	jg	.Ltsteps_loop

.Lend:
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section .rodata
.LC0:
	.double 3.0
