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
	# y = alpha * (A * x) + beta * (B * x)
	#
	# A and B are n x n matrices stored row-major.
	# x is a vector of length n.
	# tmp is scratch space of length n.
	# y is the output vector of length n.

	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15

	mov r10, [rsp+48]   # y (after 6 pushes, original [rsp] is now at [rsp+48])
	mov r11, rdi        # r11 = n

	xor r14, r14        # r14 = i (row index)

	# Loop over rows: compute A*x into tmp
.LA_ax_loop:
	cmp r14, r11
	je .LA_ax_done

	# For row r14, compute dot product of A's row with x
	mov r15, r11        # r15 = n (inner loop count)
	xor r12, r12        # r12 = j (column index)
	pxor xmm3, xmm3     # accumulator

	# Pointer to start of row r14 in A: A + r14 * n
	mov r13, r14
	imul r13, r11
	shl r13, 3
	leaq r13, [rdx + r13]  # r13 points to A[r14][0]

.LA_ax_inner:
	# Load A[r14][j] from r13
	movsd xmm4, [r13]

	# Load x[j]
	mov rax, r12
	shl rax, 3
	movsd xmm5, [r9 + rax]

	# Multiply and accumulate
	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	# Advance
	addq $8, r13
	inc r12
	cmp r12, r15
	jne .LA_ax_inner

	# Store tmp[r14] = accumulator
	mov rax, r14
	shl rax, 3
	movsd [r8 + rax], xmm3

	inc r14
	jmp .LA_ax_loop

.LA_ax_done:
	# Scale tmp by alpha: tmp[i] *= alpha
	xor r14, r14
.LA_scale_loop:
	cmp r14, r11
	je .LA_scale_done

	mov rax, r14
	shl rax, 3
	movsd xmm6, [r8 + rax]
	mulsd xmm6, xmm0    # alpha
	movsd [r8 + rax], xmm6

	inc r14
	jmp .LA_scale_loop

.LA_scale_done:
	# Now compute y[i] = beta * (B*x)[i] + tmp[i]
	xor r14, r14

.LA_bx_loop:
	cmp r14, r11
	je .LA_bx_done

	# For row r14, compute dot product of B's row with x
	mov r15, r11        # r15 = n
	xor r12, r12        # r12 = j
	pxor xmm3, xmm3     # accumulator

	# Pointer to start of row r14 in B: B + r14 * n
	mov r13, r14
	imul r13, r11
	shl r13, 3
	leaq r13, [rcx + r13]  # r13 points to B[r14][0]

.LA_bx_inner:
	# Load B[r14][j] from r13
	movsd xmm4, [r13]

	# Load x[j]
	mov rax, r12
	shl rax, 3
	movsd xmm5, [r9 + rax]

	# Multiply and accumulate
	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	# Advance
	addq $8, r13
	inc r12
	cmp r12, r15
	jne .LA_bx_inner

	# y[r14] = beta * xmm3 + tmp[r14]
	mulsd xmm3, xmm1    # beta

	mov rax, r14
	shl rax, 3
	movsd xmm6, [r8 + rax]
	addsd xmm3, xmm6

	movsd [r10 + rax], xmm3

	inc r14
	jmp .LA_bx_loop

.LA_bx_done:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret

	.size gesummv, .-gesummv
