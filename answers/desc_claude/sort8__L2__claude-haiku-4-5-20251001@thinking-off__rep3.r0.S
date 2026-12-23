.globl sort8

sort8:
	# rdi = n (number of elements)
	# rsi = a (pointer to array)
	
	# We'll sort each group of 8 elements in place using a sorting network
	# for 8 elements (bitonic sort network)
	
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
	
	# Apply bitonic sort network for 8 elements
	# Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
	mov	%r8, %rcx
	cmp	%r9, %rcx
	jle	.L_s1_01_done
	xchg	%r8, %r9
.L_s1_01_done:
	
	mov	%r10, %rcx
	cmp	%r11, %rcx
	jle	.L_s1_23_done
	xchg	%r10, %r11
.L_s1_23_done:
	
	mov	%r12, %rcx
	cmp	%r13, %rcx
	jle	.L_s1_45_done
	xchg	%r12, %r13
.L_s1_45_done:
	
	mov	%r14, %rcx
	cmp	%r15, %rcx
	jle	.L_s1_67_done
	xchg	%r14, %r15
.L_s1_67_done:
	
	# Stage 2: Compare pairs (0,2), (1,3), (4,6), (5,7)
	mov	%r8, %rcx
	cmp	%r10, %rcx
	jle	.L_s2_02_done
	xchg	%r8, %r10
.L_s2_02_done:
	
	mov	%r9, %rcx
	cmp	%r11, %rcx
	jle	.L_s2_13_done
	xchg	%r9, %r11
.L_s2_13_done:
	
	mov	%r12, %rcx
	cmp	%r14, %rcx
	jle	.L_s2_46_done
	xchg	%r12, %r14
.L_s2_46_done:
	
	mov	%r13, %rcx
	cmp	%r15, %rcx
	jle	.L_s2_57_done
	xchg	%r13, %r15
.L_s2_57_done:
	
	# Stage 3: Compare pairs (0,1), (2,3), (4,5), (6,7)
	mov	%r8, %rcx
	cmp	%r9, %rcx
	jle	.L_s3_01_done
	xchg	%r8, %r9
.L_s3_01_done:
	
	mov	%r10, %rcx
	cmp	%r11, %rcx
	jle	.L_s3_23_done
	xchg	%r10, %r11
.L_s3_23_done:
	
	mov	%r12, %rcx
	cmp	%r13, %rcx
	jle	.L_s3_45_done
	xchg	%r12, %r13
.L_s3_45_done:
	
	mov	%r14, %rcx
	cmp	%r15, %rcx
	jle	.L_s3_67_done
	xchg	%r14, %r15
.L_s3_67_done:
	
	# Stage 4: Compare pairs (0,4), (1,5), (2,6), (3,7)
	mov	%r8, %rcx
	cmp	%r12, %rcx
	jle	.L_s4_04_done
	xchg	%r8, %r12
.L_s4_04_done:
	
	mov	%r9, %rcx
	cmp	%r13, %rcx
	jle	.L_s4_15_done
	xchg	%r9, %r13
.L_s4_15_done:
	
	mov	%r10, %rcx
	cmp	%r14, %rcx
	jle	.L_s4_26_done
	xchg	%r10, %r14
.L_s4_26_done:
	
	mov	%r11, %rcx
	cmp	%r15, %rcx
	jle	.L_s4_37_done
	xchg	%r11, %r15
.L_s4_37_done:
	
	# Stage 5: Compare pairs (0,2), (1,3), (4,6), (5,7)
	mov	%r8, %rcx
	cmp	%r10, %rcx
	jle	.L_s5_02_done
	xchg	%r8, %r10
.L_s5_02_done:
	
	mov	%r9, %rcx
	cmp	%r11, %rcx
	jle	.L_s5_13_done
	xchg	%r9, %r11
.L_s5_13_done:
	
	mov	%r12, %rcx
	cmp	%r14, %rcx
	jle	.L_s5_46_done
	xchg	%r12, %r14
.L_s5_46_done:
	
	mov	%r13, %rcx
	cmp	%r15, %rcx
	jle	.L_s5_57_done
	xchg	%r13, %r15
.L_s5_57_done:
	
	# Stage 6: Compare pairs (0,1), (2,3), (4,5), (6,7)
	mov	%r8, %rcx
	cmp	%r9, %rcx
	jle	.L_s6_01_done
	xchg	%r8, %r9
.L_s6_01_done:
	
	mov	%r10, %rcx
	cmp	%r11, %rcx
	jle	.L_s6_23_done
	xchg	%r10, %r11
.L_s6_23_done:
	
	mov	%r12, %rcx
	cmp	%r13, %rcx
	jle	.L_s6_45_done
	xchg	%r12, %r13
.L_s6_45_done:
	
	mov	%r14, %rcx
	cmp	%r15, %rcx
	jle	.L_s6_67_done
	xchg	%r14, %r15
.L_s6_67_done:
	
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
	ret
