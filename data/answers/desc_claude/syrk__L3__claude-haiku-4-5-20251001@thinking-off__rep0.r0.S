	.text
	.globl syrk

syrk:
	# Arguments:
	# rdi = n (dimension of C)
	# rsi = m (number of columns in A)
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = C (pointer to C matrix)
	# rcx = A (pointer to A matrix)
	
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Save arguments
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = m
	mov	%rdx, %r14		# r14 = C
	mov	%rcx, %r15		# r15 = A
	movsd	%xmm0, -8(%rsp)	# Save alpha on stack
	movsd	%xmm1, -16(%rsp)	# Save beta on stack
	sub	$16, %rsp
	
	# Check if n < 1 or m < 1
	cmp	$1, %r12
	jl	.done
	cmp	$1, %r13
	jl	.done
	
	xor	%rbx, %rbx		# rbx = i (outer loop counter)
	
.loop_i:
	cmp	%rbx, %r12		# if i >= n, exit
	jle	.done
	
	xor	%r8, %r8		# r8 = j (inner loop counter)
	
.loop_j:
	cmp	%r8, %rbx		# if j > i, next i
	jl	.next_i
	
	# Compute dot product: sum of A[i,k] * A[j,k] for k=0..m-1
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = 0 (accumulator for dot product)
	vxorpd	%xmm3, %xmm3, %xmm3	# xmm3 = 0 (scalar accumulator)
	
	xor	%r9, %r9		# r9 = k (loop for dot product)
	
	# Process m elements with AVX2 (4 doubles at a time)
	mov	%r13, %r10
	shr	$2, %r10		# r10 = m / 4
	
.loop_dot:
	cmp	%r9, %r10
	jle	.dot_remainder
	
	# Load A[i, k..k+3]
	mov	%rbx, %rax
	imul	%r13, %rax
	add	%r9, %rax
	shl	$3, %rax
	vmovupd	(%r15, %rax), %ymm4
	
	# Load A[j, k..k+3]
	mov	%r8, %rax
	imul	%r13, %rax
	add	%r9, %rax
	shl	$3, %rax
	vmovupd	(%r15, %rax), %ymm5
	
	# Multiply and accumulate
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	
	add	$4, %r9
	jmp	.loop_dot
	
.dot_remainder:
	# Handle remaining elements (< 4)
	mov	%r13, %r10
	and	$3, %r10		# r10 = m % 4
	
.loop_dot_scalar:
	cmp	%r9, %r13
	jle	.dot_done
	
	mov	%rbx, %rax
	imul	%r13, %rax
	add	%r9, %rax
	shl	$3, %rax
	movsd	(%r15, %rax), %xmm4
	
	mov	%r8, %rax
	imul	%r13, %rax
	add	%r9, %rax
	shl	$3, %rax
	movsd	(%r15, %rax), %xmm5
	
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm3
	
	inc	%r9
	jmp	.loop_dot_scalar
	
.dot_done:
	# Sum up ymm2 elements
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	addsd	%xmm2, %xmm3
	
	# C[i,j] = alpha * dot_product + beta * C[i,j]
	mov	%rbx, %rax
	imul	%r12, %rax
	add	%r8, %rax
	shl	$3, %rax
	
	movsd	-8(%rsp), %xmm0	# Load alpha
	movsd	-16(%rsp), %xmm1	# Load beta
	
	mulsd	%xmm0, %xmm3		# alpha * dot
	
	movsd	(%r14, %rax), %xmm4	# Load C[i,j]
	mulsd	%xmm1, %xmm4		# beta * C[i,j]
	
	addsd	%xmm4, %xmm3		# result
	movsd	%xmm3, (%r14, %rax)	# Store back to C[i,j]
	
	inc	%r8
	jmp	.loop_j
	
.next_i:
	inc	%rbx
	jmp	.loop_i
	
.done:
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
