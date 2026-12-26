	.file	"gesummv.S"
	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V calling convention for x86-64:
	# rdi = n
	# rsi = alpha
	# rdx = beta
	# rcx = A (ptr)
	# r8  = B (ptr)
	# r9  = tmp (ptr)
	# [rsp+8] = x (ptr)
	# [rsp+16] = y (ptr)

	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Load arguments from stack
	mov	rax, [rbp+16]	# x ptr
	mov	rcx, [rbp+24]	# y ptr

	# Move pointer args to callee-saved / usable regs
	mov	r13, rcx		# r13 = A
	mov	r14, r8		# r14 = B
	mov	r15, r9		# r15 = tmp

	# alpha is in rsi (xmm0), beta is in rdx (xmm1)
	# We'll use xmm0 for alpha, xmm1 for beta
	movsd	xmm0, [rbp+32]	# alpha
	movsd	xmm1, [rbp+40]	# beta

	# n is in rdi
	mov	rbx, rdi		# rbx = n

	# Save the pointers to x, y, alpha, beta in callee-saved regs
	# We need to keep x, y, alpha, beta for later use
	# Let's use xmm2 for alpha, xmm3 for beta to free xmm0/xmm1
	movsd	xmm2, [rbp+32]	# xmm2 = alpha
	movsd	xmm3, [rbp+40]	# xmm3 = beta

	# rax = x
	# rcx = y
	# rbx = n
	# r13 = A
	# r14 = B
	# r15 = tmp

	# Compute Ax into tmp, then Bx, then combine
	# Loop 1: tmp[i] = sum_j A[i,j] * x[j]
	# i from 0 to n-1

	mov	rax, 0		# i = 0
	.next_loop_1:
	# tmp[i] = 0
	movsd	xmm0, [r15 + rax*8]	# load tmp[i] (will be overwritten)
	# Actually, we compute the dot product fresh
	# tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	# Start with accumulator = 0
	pxor	xmm0, xmm0		# accumulator for A dot x
	pxor	xmm1, xmm1		# accumulator for B dot x (we'll do both in same loop)

	mov	rdi, 0		# j = 0
	.next_inner:
	# Load A[i*n + j] and B[i*n + j]
	mov	rsi, rax		# i
	mov	rsi, [r13 + rsi*8 + rdi*8]	# No, this is wrong. rsi is pointer, not data
	# Let me restructure

	# This approach is getting messy. Let me redo.

	# Actually, let me just do two separate loops.
	# Loop 1: compute tmp = A*x
	# Loop 2: compute y = alpha*tmp + beta*(B*x), where B*x is computed on the fly

	# But I already started the loop. Let me abort and restart cleanly.

	jmp	.end_setup

	.end_setup:
	# Clean state
	mov	r13, [rbp+8]		# A
	mov	r14, [rbp+16]		# B  -- wait, this is x. Let me re-examine.

	# Let me reload properly from the saved stack frame.
	# The original arguments are:
	# rdi = n -> [rbp+8]
	# rsi = alpha -> [rbp+16]
	# rdx = beta -> [rbp+24]
	# rcx = A -> [rbp+32]
	# r8 = B -> [rbp+40]
	# r9 = tmp -> [rbp+48]
	# [rbp+56] = x
	# [rbp+64] = y

	# But I've already clobbered some of these. Let me reload from the saved values.
	# Actually, I saved n in rbx. Let me just reload the pointers I need.

	mov	rax, [rbp+56]		# x
	mov	rcx, [rbp+64]		# y
	mov	r13, [rbp+32]		# A
	mov	r14, [rbp+40]		# B
	mov	r15, [rbp+48]		# tmp
	movsd	xmm2, [rbp+16]	# alpha
	movsd	xmm3, [rbp+24]	# beta

	# Now: rbx = n, rax = x, rcx = y, r13 = A, r14 = B, r15 = tmp, xmm2 = alpha, xmm3 = beta

	# Loop 1: tmp[i] = sum_j A[i*n+j] * x[j]
	mov	rdi, 0		# i
	.loop1:
	cmp	rdi, rbx
	jge	.loop1_done

	pxor	xmm0, xmm0		# accumulator for row i of A dotted with x
	mov	rsi, rdi		# i
	mov	rsi, rsi			# just i
	# A row i starts at A + i*n
	# We'll iterate j from 0 to n-1
	mov	rdx, 0		# j
	.inner1:
	cmp	rdx, rbx
	jge	.inner1_done
	# Load A[i*n + j]
	lea	r8, [r13 + rdi*rbx*8]	# base of row i of A
	# r8 = A + i*n*8
	# Now load A[i*n + j] = *(r8 + j*8)
	movsd	xmm1, [r8 + rdx*8]
	# Load x[j]
	movsd	xmm4, [rax + rdx*8]
	mulsd	xmm1, xmm4
	addsd	xmm0, xmm1
	inc	rdx
	jmp	.inner1
	.inner1_done:
	# Store tmp[i] = xmm0
	movsd	[r15 + rdi*8], xmm0
	inc	rdi
	jmp	.loop1
	.loop1_done:

	# Loop 2: y[i] = alpha * tmp[i] + beta * (sum_j B[i*n+j] * x[j])
	mov	rdi, 0		# i
	.loop2:
	cmp	rdi, rbx
	jge	.loop2_done

	# Compute Bx_i = sum_j B[i*n+j] * x[j]
	pxor	xmm0, xmm0
	lea	r8, [r14 + rdi*rbx*8]	# base of row i of B
	mov	rdx, 0
	.inner2:
	cmp	rdx, rbx
	jge	.inner2_done
	movsd	xmm1, [r8 + rdx*8]
	movsd	xmm4, [rax + rdx*8]
	mulsd	xmm1, xmm4
	addsd	xmm0, xmm1
	inc	rdx
	jmp	.inner2
	.inner2_done:

	# y[i] = alpha * tmp[i] + beta * xmm0
	movsd	xmm4, [r15 + rdi*8]	# tmp[i]
	mulsd	xmm4, xmm2		# alpha * tmp[i]
	mulsd	xmm0, xmm3		# beta * (B*x)[i]
	addsd	xmm4, xmm0
	movsd	[rcx + rdi*8], xmm4

	inc	rdi
	jmp	.loop2
	.loop2_done:

	# Epilogue
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
