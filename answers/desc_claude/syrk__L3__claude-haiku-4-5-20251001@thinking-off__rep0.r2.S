	.text
	.globl syrk

syrk:
	# Arguments (System V calling convention):
	# rdi = n
	# rsi = m
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = C
	# rcx = A
	
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$16, %rsp		# Align stack to 16 bytes and reserve space
	
	# Save arguments and FP values
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = m
	mov	%rdx, %r14		# r14 = C
	mov	%rcx, %r15		# r15 = A
	movsd	%xmm0, -56(%rbp)	# Save alpha at [rbp-56]
	movsd	%xmm1, -48(%rbp)	# Save beta at [rbp-48]
	
	# Outer loop: i from 0 to n-1
	xor	%rbx, %rbx		# rbx = i
	
.loop_i:
	cmp	%r12, %rbx		# if i >= n, done
	jge	.done
	
	# Inner loop: j from 0 to i (inclusive)
	xor	%r8, %r8		# r8 = j
	
.loop_j:
	cmp	%rbx, %r8		# if j > i, next i
	jg	.next_i
	
	# Compute dot product: sum of A[i,k] * A[j,k] for k=0..m-1
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = accumulator
	vxorpd	%xmm3, %xmm3, %xmm3	# xmm3 = scalar accumulator
	
	xor	%r9, %r9		# r9 = k
	
	# Process 4 doubles at a time with AVX2
	mov	%r13, %r10
	shr	$2, %r10		# r10 = m / 4
	
.loop_dot_vec:
	cmp	%r10, %r9
	jge	.dot_remainder
	
	# Calculate offset for A[i, r9]
	mov	%rbx, %rax
	imul	%r13, %rax		# rax = i * m
	add	%r9, %rax		# rax = i * m + k
	shl	$3, %rax		# rax = byte offset
	
	# Load A[i, k..k+3]
	vmovupd	(%r15, %rax), %ymm4
	
	# Calculate offset for A[j, r9]
	mov	%r8, %rax
	imul	%r13, %rax		# rax = j * m
	add	%r9, %rax		# rax = j * m + k
	shl	$3, %rax		# rax = byte offset
	
	# Load A[j, k..k+3]
	vmovupd	(%r15, %rax), %ymm5
	
	# Multiply and accumulate
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	
	add	$4, %r9
	jmp	.loop_dot_vec
	
.dot_remainder:
	# Handle remaining elements (0 to 3)
	mov	%r13, %r10
	and	$3, %r10		# r10 = m % 4
	
.loop_dot_scalar:
	cmp	%r13, %r9		# if k >= m, done
	jge	.dot_done
	
	# Calculate offset for A[i, r9]
	mov	%rbx, %rax
	imul	%r13, %rax		# rax = i * m
	add	%r9, %rax		# rax = i * m + k
	shl	$3, %rax		# rax = byte offset
	
	# Load A[i, k]
	movsd	(%r15, %rax), %xmm4
	
	# Calculate offset for A[j, r9]
	mov	%r8, %rax
	imul	%r13, %rax		# rax = j * m
	add	%r9, %rax		# rax = j * m + k
	shl	$3, %rax		# rax = byte offset
	
	# Load A[j, k]
	movsd	(%r15, %rax), %xmm5
	
	# Multiply and accumulate
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm3
	
	inc	%r9
	jmp	.loop_dot_scalar
	
.dot_done:
	# Horizontal sum of ymm2 into xmm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	
	# Sum the two doubles in xmm2
	movapd	%xmm2, %xmm4
	unpckhpd	%xmm2, %xmm4
	addsd	%xmm4, %xmm2
	
	# Add scalar accumulator
	addsd	%xmm2, %xmm3
	
	# Compute C[i,j] = alpha * dot_product + beta * C[i,j]
	# Calculate offset: (i * n + j) * 8
	mov	%rbx, %rax
	imul	%r12, %rax		# rax = i * n
	add	%r8, %rax		# rax = i * n + j
	shl	$3, %rax		# rax = byte offset
	
	# Load alpha and beta
	movsd	-56(%rbp), %xmm0	# alpha
	movsd	-48(%rbp), %xmm1	# beta
	
	# Compute alpha * dot_product
	mulsd	%xmm0, %xmm3
	
	# Load C[i,j]
	movsd	(%r14, %rax), %xmm4
	
	# Compute beta * C[i,j]
	mulsd	%xmm1, %xmm4
	
	# Add and store
	addsd	%xmm4, %xmm3
	movsd	%xmm3, (%r14, %rax)
	
	# Next j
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
