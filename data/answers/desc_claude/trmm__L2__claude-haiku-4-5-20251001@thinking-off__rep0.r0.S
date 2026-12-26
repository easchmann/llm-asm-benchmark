	.text
	.globl trmm

	# Arguments (System V AMD64 ABI):
	# rdi = m
	# rsi = n
	# xmm0 = alpha (double)
	# rdx = A (pointer)
	# rcx = B (pointer)

trmm:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Save arguments
	mov	%rdi, %r12		# r12 = m
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B
	
	# Broadcast alpha to all lanes of a vector
	movddup	%xmm0, %xmm0	# xmm0 = [alpha, alpha]
	
	# Process each row i from 0 to m-1
	xor	%r8, %r8		# r8 = i (row counter)
	
.L_row_loop:
	cmp	%r12, %r8
	jge	.L_done
	
	# For row i, we need to compute:
	# B[i, 0..n-1] = alpha * (B[i, 0..n-1] + sum(A[k, i] * B[k, 0..n-1] for k = i+1..m-1))
	
	# First, multiply the current B[i, :] by alpha
	mov	%r8, %rax		# rax = i
	imul	%r13, %rax		# rax = i * n (offset to B[i, 0])
	
	# Apply alpha to B[i, 0..n-1]
	lea	(%r15, %rax, 8), %rbx	# rbx = &B[i, 0]
	mov	%r13, %rcx		# rcx = n
	
	# Process n elements in chunks where possible
	xor	%r9, %r9		# r9 = j (column counter within row)
	
.L_alpha_loop:
	cmp	%rcx, %r9
	jge	.L_alpha_done
	
	# Handle up to 4 doubles at a time with AVX2 if possible
	mov	%rcx, %rax
	sub	%r9, %rax		# rax = remaining columns
	
	cmp	$4, %rax
	jl	.L_alpha_single
	
	# Load 4 doubles and multiply by alpha
	vmovupd	(%rbx, %r9, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx, %r9, 8)
	add	$4, %r9
	jmp	.L_alpha_loop
	
.L_alpha_single:
	# Handle remaining single doubles
	vmovsd	(%rbx, %r9, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx, %r9, 8)
	add	$1, %r9
	jmp	.L_alpha_loop
	
.L_alpha_done:
	
	# Now add contributions from rows k = i+1..m-1
	# For each k, add alpha * A[k, i] * B[k, 0..n-1] to B[i, 0..n-1]
	
	mov	%r8, %r10		# r10 = i
	add	$1, %r10		# r10 = i+1 (start of k loop)
	
.L_k_loop:
	cmp	%r12, %r10
	jge	.L_row_loop_next
	
	# Get A[k, i]
	mov	%r10, %rax
	imul	%r12, %rax		# rax = k * m
	add	%r8, %rax		# rax = k * m + i
	movsd	(%r14, %rax, 8), %xmm1	# xmm1 = A[k, i]
	mulsd	%xmm0, %xmm1		# xmm1 = alpha * A[k, i]
	
	# Broadcast this value
	movddup	%xmm1, %xmm1	# xmm1 = [alpha*A[k,i], alpha*A[k,i]]
	
	# Get offsets
	mov	%r8, %rax
	imul	%r13, %rax		# rax = i * n (offset to B[i, 0])
	
	mov	%r10, %rcx
	imul	%r13, %rcx		# rcx = k * n (offset to B[k, 0])
	
	lea	(%r15, %rax, 8), %rbx	# rbx = &B[i, 0]
	lea	(%r15, %rcx, 8), %r11	# r11 = &B[k, 0]
	
	# Add alpha * A[k, i] * B[k, j] to B[i, j] for all j
	xor	%r9, %r9		# r9 = j
	
.L_add_loop:
	cmp	%r13, %r9
	jge	.L_k_loop_next
	
	mov	%r13, %rax
	sub	%r9, %rax		# rax = remaining columns
	
	cmp	$4, %rax
	jl	.L_add_single
	
	# Load 4 doubles from B[k, j..j+3], multiply, and add to B[i, j..j+3]
	vmovupd	(%r11, %r9, 8), %ymm2	# ymm2 = B[k, j..j+3]
	vmovupd	(%rbx, %r9, 8), %ymm3	# ymm3 = B[i, j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2	# ymm2 *= alpha*A[k,i]
	vaddpd	%ymm2, %ymm3, %ymm3	# ymm3 += ymm2
	vmovupd	%ymm3, (%rbx, %r9, 8)
	add	$4, %r9
	jmp	.L_add_loop
	
.L_add_single:
	vmovsd	(%r11, %r9, 8), %xmm2	# xmm2 = B[k, j]
	vmovsd	(%rbx, %r9, 8), %xmm3	# xmm3 = B[i, j]
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rbx, %r9, 8)
	add	$1, %r9
	jmp	.L_add_loop
	
.L_k_loop_next:
	add	$1, %r10
	jmp	.L_k_loop
	
.L_row_loop_next:
	add	$1, %r8
	jmp	.L_row_loop
	
.L_done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
