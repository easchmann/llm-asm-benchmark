	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rcx = B
	# r8 = tmp
	# r9 = x
	# [rsp] = y
	#
	# We need to compute:
	# y = alpha * (A * x) + beta * (B * x)
	#
	# A and B are n x n matrices stored row-major.
	# x is a vector of length n.
	# tmp is scratch space of length n.
	# y is the output vector of length n.

	mov r10, [rsp]      # r10 = y

	# Save callee-saved registers if we use them
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15

	# Let's think about the algorithm:
	# For each i in 0..n-1:
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	# Then:
	# For each i in 0..n-1:
	#   tmp[i] = alpha * tmp[i]
	# For each i in 0..n-1:
	#   y[i] = beta * sum_{j=0}^{n-1} B[i*n+j] * x[j] + tmp[i]
	#
	# Alternatively, we can compute A*x into tmp, scale by alpha, then add beta*(B*x) to get y.

	mov r12, rdi        # r12 = n

	# First compute A*x into tmp
	# tmp[i] = sum_j A[i*n+j] * x[j]

	# r12 = n
	# We'll iterate over rows i = 0, 1, ..., n-1
	# For each row i, we compute dot product of A's row i with x, store in tmp[i]

	mov r13, rdi        # r13 = n (for stride)

	# Load alpha into a register we can use
	movsd xmm2, [rsp-8]  # No wait, alpha is in xmm0. Let's just keep it in xmm0.
	# Actually, let me re-read: xmm0 = alpha, xmm1 = beta

	# Let me reload from the saved stack or just use the input registers.
	# In System V, xmm0 and xmm1 contain alpha and beta on entry.
	# But we need to be careful - let's save them.
	# Actually, we can just use them directly. Let me check if any callee-saved XMM regs are needed.
	# We'll use xmm0 = alpha, xmm1 = beta.

	mov r14, rdi        # r14 = n

	# r15 = 0 (loop index i)
	xor r15, r15

	# Loop: for i = 0 to n-1
	#   Compute dot product of A's row i with x, store in tmp[i]

.LA_loop_ax:
	# Start of outer loop for A*x
	cmp r15, r14
	je .LA_done_ax

	# Compute dot product for row i of A with x
	# A's row i starts at A + i*n
	# tmp[i] is at tmp + i*8 (double)

	# r14 = n
	# r15 = i
	# Need to compute: sum_j A[r15 * n + j] * x[j] for j=0..n-1

	# Let's use a simple unrolled loop or just a straight loop
	# For simplicity, let's do a straight loop

	mov r13, r14        # r13 = n (inner loop count)
	xor r12, r12        # r12 = j (inner loop index)
	pxor xmm3, xmm3     # accumulator for dot product

.LA_inner_ax:
	# A element: A[r15 * r14 + r12]
	# x element: x[r12]

	# Compute index: r15 * r14 + r12
	mov rax, r15
	mul r14             # rax = r15 * r14
	add rax, r12        # rax = r15 * r14 + r12
	mov rax, [rdx + rax*8]  # No, this loads 8 bytes from address, but we want the double value
	# Actually:
	# addr = rdx + (r15*r14 + r12) * 8
	mov rax, r15
	mul r14
	add rax, r12
	shl rax, 3
	leaq rax, [rdx + rax]
	movsd xmm4, [rax]

	# Load x[r12]
	mov rax, r12
	shl rax, 3
	leaq rax, [r9 + rax]
	movsd xmm5, [rax]

	# Multiply and accumulate
	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	# Next j
	inc r12
	cmp r12, r13
	jne .LA_inner_ax

	# Store result in tmp[i]
	# tmp + i*8
	mov rax, r15
	shl rax, 3
	leaq rax, [r8 + rax]
	movsd [rax], xmm3

	# Next i
	inc r15
	jmp .LA_loop_ax

.LA_done_ax:
	# Now tmp contains A*x
	# Scale tmp by alpha
	# tmp[i] = alpha * tmp[i] for all i

	xor r15, r15
	mov r14, rdi        # r14 = n

.LA_scale_alpha:
	cmp r15, r14
	je .LA_done_scale

	# tmp[i] *= alpha
	mov rax, r15
	shl rax, 3
	leaq rax, [r8 + rax]
	movsd xmm6, [rax]
	mulsd xmm6, xmm0    # alpha is in xmm0
	movsd [rax], xmm6

	inc r15
	jmp .LA_scale_alpha

.LA_done_scale:
	# Now compute B*x and accumulate: y[i] = beta * (B*x)[i] + tmp[i]
	# For each i:
	#   dot = sum_j B[i*n+j] * x[j]
	#   y[i] = beta * dot + tmp[i]

	xor r15, r15

.LA_loop_bx:
	cmp r15, r14
	je .LA_done_bx

	# Compute dot product for row i of B with x
	mov r13, r14
	xor r12, r12
	pxor xmm3, xmm3

.LA_inner_bx:
	# B element: B[r15 * r14 + r12]
	mov rax, r15
	mul r14
	add rax, r12
	shl rax, 3
	leaq rax, [rcx + rax]
	movsd xmm4, [rax]

	# Load x[r12]
	mov rax, r12
	shl rax, 3
	leaq rax, [r9 + rax]
	movsd xmm5, [rax]

	# Multiply and accumulate
	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	inc r12
	cmp r12, r13
	jne .LA_inner_bx

	# y[i] = beta * xmm3 + tmp[i]
	# First: beta * dot
	mulsd xmm3, xmm1    # beta is in xmm1

	# Load tmp[i]
	mov rax, r15
	shl rax, 3
	leaq rax, [r8 + rax]
	movsd xmm6, [rax]
	addsd xmm3, xmm6

	# Store in y[i]
	mov rax, r15
	shl rax, 3
	leaq rax, [r10 + rax]
	movsd [rax], xmm3

	inc r15
	jmp .LA_loop_bx

.LA_done_bx:
	# Done
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret

	.size gesummv, .-gesummv
