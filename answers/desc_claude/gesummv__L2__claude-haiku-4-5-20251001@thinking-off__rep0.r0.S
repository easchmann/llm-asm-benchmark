.globl gesummv

.section .text
gesummv:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# xmm0 = alpha (double)
	# xmm1 = beta (double)
	# rsi = A (pointer)
	# rdx = B (pointer)
	# rcx = tmp (pointer)
	# r8 = x (pointer)
	# r9 = y (pointer)
	
	# Save registers we'll use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Save alpha and beta
	movsd %xmm0, -8(%rsp)
	movsd %xmm1, -16(%rsp)
	sub $16, %rsp
	
	mov %rdi, %r12			# r12 = n
	mov %rsi, %r13			# r13 = A
	mov %rdx, %r14			# r14 = B
	mov %rcx, %r15			# r15 = tmp
	mov %r8, %rbx			# rbx = x
	mov %r9, %r10			# r10 = y
	
	# Compute tmp = A * x
	xor %r11d, %r11d		# r11 = i (row counter)
	
.loop_row_A:
	cmp %r12, %r11			# if i >= n, done
	jge .done_A
	
	xorpd %xmm2, %xmm2		# xmm2 = sum for tmp[i]
	xor %rcx, %rcx			# rcx = j (column counter)
	
.loop_col_A:
	cmp %r12, %rcx			# if j >= n, done with row
	jge .done_row_A
	
	# Calculate offset: A[i*n + j]
	mov %r11, %rax
	imul %r12, %rax
	add %rcx, %rax
	shl $3, %rax			# multiply by 8 (sizeof double)
	
	# Load A[i*n + j] and x[j]
	movsd (%r13, %rax), %xmm3
	mov %rcx, %rax
	shl $3, %rax
	movsd (%rbx, %rax), %xmm4
	
	# Multiply and accumulate
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	inc %rcx
	jmp .loop_col_A
	
.done_row_A:
	# Store tmp[i] = sum
	mov %r11, %rax
	shl $3, %rax
	movsd %xmm2, (%r15, %rax)
	
	inc %r11
	jmp .loop_row_A
	
.done_A:
	# Now compute y = alpha * tmp + beta * B * x
	xor %r11d, %r11d		# r11 = i (row counter)
	
.loop_row_y:
	cmp %r12, %r11			# if i >= n, done
	jge .done_y
	
	xor %rcx, %rcx			# rcx = j (column counter)
	xorpd %xmm2, %xmm2		# xmm2 = sum for B*x[i]
	
.loop_col_B:
	cmp %r12, %rcx			# if j >= n, done with row
	jge .done_row_B
	
	# Calculate offset: B[i*n + j]
	mov %r11, %rax
	imul %r12, %rax
	add %rcx, %rax
	shl $3, %rax
	
	# Load B[i*n + j] and x[j]
	movsd (%r14, %rax), %xmm3
	mov %rcx, %rax
	shl $3, %rax
	movsd (%rbx, %rax), %xmm4
	
	# Multiply and accumulate
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	inc %rcx
	jmp .loop_col_B
	
.done_row_B:
	# Load alpha and beta from stack
	movsd 8(%rsp), %xmm0		# xmm0 = alpha
	movsd (%rsp), %xmm1		# xmm1 = beta
	
	# Load tmp[i]
	mov %r11, %rax
	shl $3, %rax
	movsd (%r15, %rax), %xmm3
	
	# y[i] = alpha * tmp[i] + beta * (B*x)[i]
	mulsd %xmm0, %xmm3		# xmm3 = alpha * tmp[i]
	mulsd %xmm1, %xmm2		# xmm2 = beta * (B*x)[i]
	addsd %xmm2, %xmm3
	
	# Store y[i]
	mov %r11, %rax
	shl $3, %rax
	movsd %xmm3, (%r10, %rax)
	
	inc %r11
	jmp .loop_row_y
	
.done_y:
	# Restore stack and registers
	add $16, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
