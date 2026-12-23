.globl sort8

sort8:
	# rdi = n (number of elements)
	# rsi = a (pointer to array)
	
	# Save callee-saved registers
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	test	%rdi, %rdi
	jz	.L_done
	
	xor	%rax, %rax		# rax = group index (g)
	
.L_group_loop:
	cmp	%rax, %rdi
	jle	.L_done
	
	# Load 8 elements starting at a[8*rax]
	mov	(%rsi, %rax, 8), %r8	# a[8g]
	mov	8(%rsi, %rax, 8), %r9	# a[8g+1]
	mov	16(%rsi, %rax, 8), %r10	# a[8g+2]
	mov	24(%rsi, %rax, 8), %r11	# a[8g+3]
	mov	32(%rsi, %rax, 8), %r12	# a[8g+4]
	mov	40(%rsi, %rax, 8), %r13	# a[8g+5]
	mov	48(%rsi, %rax, 8), %r14	# a[8g+6]
	mov	56(%rsi, %rax, 8), %r15	# a[8g+7]
	
	# Bitonic sort network for 8 elements
	# Stage 1: distance 4
	cmp	%r12, %r8
	jle	.L_s1_04
	xchg	%r8, %r12
.L_s1_04:
	cmp	%r13, %r9
	jle	.L_s1_15
	xchg	%r9, %r13
.L_s1_15:
	cmp	%r14, %r10
	jle	.L_s1_26
	xchg	%r10, %r14
.L_s1_26:
	cmp	%r15, %r11
	jle	.L_s1_37
	xchg	%r11, %r15
.L_s1_37:
	
	# Stage 2: distance 2
	cmp	%r10, %r8
	jle	.L_s2_02
	xchg	%r8, %r10
.L_s2_02:
	cmp	%r11, %r9
	jle	.L_s2_13
	xchg	%r9, %r11
.L_s2_13:
	cmp	%r14, %r12
	jle	.L_s2_46
	xchg	%r12, %r14
.L_s2_46:
	cmp	%r15, %r13
	jle	.L_s2_57
	xchg	%r13, %r15
.L_s2_57:
	
	# Stage 3: distance 1
	cmp	%r9, %r8
	jle	.L_s3_01
	xchg	%r8, %r9
.L_s3_01:
	cmp	%r11, %r10
	jle	.L_s3_23
	xchg	%r10, %r11
.L_s3_23:
	cmp	%r13, %r12
	jle	.L_s3_45
	xchg	%r12, %r13
.L_s3_45:
	cmp	%r15, %r14
	jle	.L_s3_67
	xchg	%r14, %r15
.L_s3_67:
	
	# Stage 4: distance 2
	cmp	%r10, %r8
	jle	.L_s4_02
	xchg	%r8, %r10
.L_s4_02:
	cmp	%r11, %r9
	jle	.L_s4_13
	xchg	%r9, %r11
.L_s4_13:
	cmp	%r14, %r12
	jle	.L_s4_46
	xchg	%r12, %r14
.L_s4_46:
	cmp	%r15, %r13
	jle	.L_s4_57
	xchg	%r13, %r15
.L_s4_57:
	
	# Stage 5: distance 1
	cmp	%r9, %r8
	jle	.L_s5_01
	xchg	%r8, %r9
.L_s5_01:
	cmp	%r11, %r10
	jle	.L_s5_23
	xchg	%r10, %r11
.L_s5_23:
	cmp	%r13, %r12
	jle	.L_s5_45
	xchg	%r12, %r13
.L_s5_45:
	cmp	%r15, %r14
	jle	.L_s5_67
	xchg	%r14, %r15
.L_s5_67:
	
	# Write back sorted elements
	mov	%r8, (%rsi, %rax, 8)
	mov	%r9, 8(%rsi, %rax, 8)
	mov	%r10, 16(%rsi, %rax, 8)
	mov	%r11, 24(%rsi, %rax, 8)
	mov	%r12, 32(%rsi, %rax, 8)
	mov	%r13, 40(%rsi, %rax, 8)
	mov	%r14, 48(%rsi, %rax, 8)
	mov	%r15, 56(%rsi, %rax, 8)
	
	add	$8, %rax
	jmp	.L_group_loop
	
.L_done:
	# Restore callee-saved registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret
