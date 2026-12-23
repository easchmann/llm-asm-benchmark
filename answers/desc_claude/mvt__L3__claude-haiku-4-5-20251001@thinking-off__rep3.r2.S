	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments (System V x86-64 calling convention):
	# rdi = n (long)
	# rsi = x1 (double*)
	# rdx = x2 (double*)
	# rcx = y_1 (const double*)
	# r8  = y_2 (const double*)
	# r9  = A (const double*)
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Save arguments
	mov %rdi, %r12		# r12 = n
	mov %rsi, %r13		# r13 = x1
	mov %rdx, %r14		# r14 = x2
	mov %rcx, %r15		# r15 = y_1
	mov %r8, %rbx		# rbx = y_2
	mov %r9, %r10		# r10 = A
	
	test %r12, %r12
	jle .mvt_done
	
	# First part: x1 += A * y_1
	# Loop over rows i
	xor %r11, %r11		# r11 = i (row index)
	
.mvt_loop_i:
	cmp %r11, %r12
	jge .mvt_part2
	
	# Load x1[i]
	movsd (%r13, %r11, 8), %xmm0
	
	# Compute dot product of row i with y_1
	xorpd %xmm1, %xmm1	# accumulator = 0.0
	
	xor %r8, %r8		# j = 0
	
.mvt_loop_j1:
	cmp %r8, %r12
	jge .mvt_dot1_done
	
	# A[i*n + j]
	mov %r11, %rax
	imul %r12, %rax
	add %r8, %rax
	shl $3, %rax		# multiply by 8 for byte offset
	
	movsd (%r10, %rax), %xmm2	# A[i*n + j]
	movsd (%r15, %r8, 8), %xmm3	# y_1[j]
	
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	
	inc %r8
	jmp .mvt_loop_j1
	
.mvt_dot1_done:
	# x1[i] += sum
	addsd %xmm1, %xmm0
	movsd %xmm0, (%r13, %r11, 8)
	
	inc %r11
	jmp .mvt_loop_i
	
	# Second part: x2 += A^T * y_2
	# Loop over columns j (which correspond to rows of A^T)
.mvt_part2:
	xor %r11, %r11		# r11 = j (column index)
	
.mvt_loop_j2:
	cmp %r11, %r12
	jge .mvt_done
	
	# Load x2[j]
	movsd (%r14, %r11, 8), %xmm0
	
	# Compute dot product of column j (row j of A^T) with y_2
	xorpd %xmm1, %xmm1	# accumulator = 0.0
	
	xor %r8, %r8		# i = 0
	
.mvt_loop_i2:
	cmp %r8, %r12
	jge .mvt_dot2_done
	
	# A[i*n + j]
	mov %r8, %rax
	imul %r12, %rax
	add %r11, %rax
	shl $3, %rax		# multiply by 8 for byte offset
	
	movsd (%r10, %rax), %xmm2	# A[i*n + j]
	movsd (%rbx, %r8, 8), %xmm3	# y_2[i]
	
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	
	inc %r8
	jmp .mvt_loop_i2
	
.mvt_dot2_done:
	# x2[j] += sum
	addsd %xmm1, %xmm0
	movsd %xmm0, (%r14, %r11, 8)
	
	inc %r11
	jmp .mvt_loop_j2
	
.mvt_done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	
	.size mvt, .-mvt
