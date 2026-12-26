	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Prologue
	push	%rbp
	mov	%rsp, %rbp

	# Save callee-saved registers we'll use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Arguments:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8  = x
	# r9  = y

	mov	%rdi, %r12		# n
	mov	%rsi, %r13		# A
	mov	%rdx, %r14		# B
	mov	%rcx, %r15		# tmp
	# r8 = x, r9 = y

	# First compute tmp = A * x
	# We'll loop over rows of A
	xor	%r10, %r10		# i = 0 (row index)

row_loop_A:
	cmp	%r12, %r10
	jge	done_A

	# Compute dot product of row i of A with x
	xorpd	%xmm2, %xmm2	# acc = 0
	xor	%r11, %r11		# j = 0

	# Process 4 elements at a time (AVX2)
	mov	%r12, %rax
	shr	$2, %rax		# n/4 iterations
	imul	$4, %rax, %rbx	# 4*rax elements processed

	# Compute row offset: i*n
	mov	%r10, %rdx
	imul	%r12, %rdx
	# Now row offset in rdx

	# Vectors for dot product
	vxorpd	%ymm3, %ymm3, %ymm3	# sum vector

	# Loop over j in steps of 4
	xor	%r11, %r11		# j = 0

vector_loop_A:
	cmp	%rbx, %r11
	jge	scalar_loop_A

	# Load 4 x values
	vmovupd	(%r8,%r11,8), %ymm4
	# Load 4 A values: A[i*n + j]
	vmovupd	(%r13,%rdx,8), %ymm5	# but need to add j*8 to rdx
	# So compute address: r13 + (i*n + j)*8 = r13 + rdx*8 + r11*8
	# Better: compute full offset per iteration
	# Let's adjust: we'll use a separate register for address

	# Continue later with proper addressing
	# Actually we need row offset + j
	# Let's redo addressing in loop body

	# Compute address of A[i*n + j]
	# rdx contains i*n, add r11 for j
	lea	(%rdx,%r11), %rcx2	# but rcx is tmp, use rbx? no, use a scratch reg
	# We'll use rax and rbx carefully

	# Simpler: compute base address for row: A + i*n*8
	# then add j*8 for each j
	# Let's restructure loop body with computed addresses

	# We'll recompute address to keep things simple
	# Use rbx as scratch for address offset
	mov	%rdx, %rbx		# i*n
	add	%r11, %rbx		# i*n + j
	shl	$3, %rbx		# *8 for double
	vmovupd	(%r13,%rbx), %ymm4	# A[i*n + j .. j+3]
	vmovupd	(%r8,%r11,8), %ymm5	# x[j..j+3]

	vmulpd	%ymm4, %ymm5, %ymm4	# A*x
	vaddpd	%ymm4, %ymm3, %ymm3	# sum += A*x

	add	$4, %r11
	jmp	vector_loop_A

scalar_loop_A:
	# Horizontal add of ymm3
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vmovsd	%xmm3, %xmm2		# acc = sum

	# Handle remainder (n % 4)
	mov	%r12, %r11		# j = n
	# Process trailing elements
remainder_loop_A:
	cmp	%rbx, %r11
	jle	finish_row_A
	dec	%r11
	# A[i*n + j]
	mov	%rdx, %rax
	add	%r11, %rax
	shl	$3, %rax
	vmovsd	(%r13,%rax), %xmm3
	vmovsd	(%r8,%r11,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	jmp	remainder_loop_A

finish_row_A:
	# tmp[i] = acc
	vmovsd	%xmm2, (%r15,%r10,8)

	inc	%r10
	jmp	row_loop_A

done_A:
	# Now compute y = alpha*A*x + beta*B*x
	# We have tmp = A*x already
	# Compute alpha*tmp + beta*(B*x)
	# Process rows of B

	xor	%r10, %r10		# i = 0

row_loop_B:
	cmp	%r12, %r10
	jge	done_B

	# Compute dot product of row i of B with x
	xorpd	%xmm2, %xmm2	# acc = 0
	xor	%r11, %r11		# j = 0

	# Process 4 elements at a time
	mov	%r12, %rax
	shr	$2, %rax
	imul	$4, %rax, %rbx

	# Row offset for B
	mov	%r10, %rdx
	imul	%r12, %rdx

	vxorpd	%ymm3, %ymm3, %ymm3

vector_loop_B:
	cmp	%rbx, %r11
	jge	scalar_loop_B

	mov	%rdx, %rcx		# use rcx as scratch
	add	%r11, %rcx
	shl	$3, %rcx
	vmovupd	(%r14,%rcx), %ymm4	# B[i*n + j]
	vmovupd	(%r8,%r11,8), %ymm5	# x[j]
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	add	$4, %r11
	jmp	vector_loop_B

scalar_loop_B:
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vmovsd	%xmm3, %xmm2

	# Remainder
	mov	%r12, %r11
remainder_loop_B:
	cmp	%rbx, %r11
	jle	finish_row_B
	dec	%r11
	mov	%rdx, %rax
	add	%r11, %rax
	shl	$3, %rax
	vmovsd	(%r14,%rax), %xmm3
	vmovsd	(%r8,%r11,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	jmp	remainder_loop_B

finish_row_B:
	# y[i] = alpha*tmp[i] + beta*acc
	vmovsd	(%r15,%r10,8), %xmm3	# tmp[i]
	vmulsd	%xmm0, %xmm3, %xmm3	# alpha*tmp[i]
	vmulsd	%xmm1, %xmm2, %xmm2	# beta*acc
	vaddsd	%xmm3, %xmm2, %xmm2	# combined
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i]

	inc	%r10
	jmp	row_loop_B

done_B:
	# Epilogue
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gesummv, .-gesummv
