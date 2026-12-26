	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	push	rbp
	push	r12
	push	r13
	push	r14
	push	r15
	push	rbx
	push	r11
	push	r10

	mov	r12, rdi		# r12 = tsteps
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = B
	mov	rbp, rsp

	# stride_i = n*n (in elements)
	mov	rax, r13
	imul	rax, r13
	mov	rbx, rax		# rbx = n*n

	# 0.125
	movsd	%xmm0, [.Lc_0125]

	# Outer loop over tsteps
.Louter:
	test	r12, r12
	jle	.Louter_end

	# Phase 1: B from A
	# src = r14 (A), dst = r15 (B)
	mov	r8, r13		# n
	dec	r8
	dec	r8			# max_idx = n-2
	mov	r9, 1		# i = 1
.Li1:
	cmp	r9, r8
	jg	.Li1_end
	# i_off_bytes = i * n*n * 8
	mov	r10, r9
	imul	r10, rbx
	shl	r10, 3		# r10 = i*n*n*8

	mov	r11, 1		# j = 1
.Lj1:
	cmp	r11, r8
	jg	.Lj1_end
	# j_off_bytes = j * n * 8
	mov	rax, r11
	imul	rax, r13
	shl	rax, 3		# rax = j*n*8

	mov	r11, 1		# reuse r11 for k... no, need k counter
	# Let me use a different register for k. I have r10, rax, r8, r9 available somewhat.
	# Actually I used r11 for j. Let me use r10 for k... but r10 is i_off.
	# I need: i_off (r10), j_off (rax), and a k counter.
	# Let me use r11 for k, and I'll reload j each time. No, that's inefficient.
	# Let me use: r8=max_idx, r9=i, r10=i_off, r11=j, rax=j_off, and I need k.
	# I can use... hmm. Let me save j_off differently.

	# Actually, let me just use all available GPRs:
	# r8 = max_idx
	# r9 = i
	# r10 = i_off_bytes
	# r11 = j
	# rax = j_off_bytes  
	# rdx = k (I can reuse rdx since we saved A elsewhere)
	# Wait, r14 = A, r15 = B. So rdx is free.

	mov	rdx, 1		# k = 1
.Lk1:
	cmp	rdx, r8
	jg	.Lk1_end
	# src_ptr = r14 + r10 + rax + rdx*8
	# dst_ptr = r15 + r10 + rax + rdx*8
	
	# Load A[i,j,k]
	lea	rcx, [r14 + r10 + rax + rdx*8]
	movsd	%xmm1, (rcx)
	
	# Load neighbors from A
	# A[i-1,j,k]: offset -rbx*8
	movsd	%xmm2, [rcx - rbx*8]
	# A[i+1,j,k]: offset +rbx*8
	movsd	%xmm3, [rcx + rbx*8]
	# A[i,j-1,k]: offset -r13*8
	movsd	%xmm4, [rcx - r13*8]
	# A[i,j+1,k]: offset +r13*8
	movsd	%xmm5, [rcx + r13*8]
	# A[i,j,k-1]: offset -8
	movsd	%xmm6, [rcx - 8]
	# A[i,j,k+1]: offset +8
	movsd	%xmm7, [rcx + 8]
	
	# sum = (A[i-1,j,k] + A[i+1,j,k] + A[i,j-1,k] + A[i,j+1,k] + A[i,j,k-1] + A[i,j,k+1])
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm5
	addsd	%xmm6, %xmm7
	addsd	%xmm2, %xmm4
	addsd	%xmm2, %xmm6
	
	# diff = sum - 6*A[i,j,k]
	# 6 * A[i,j,k] = A + A + A + A + A + A or just use multiply
	movsd	%xmm3, %xmm1
	addsd	%xmm3, %xmm3		# 2*A
	addsd	%xmm3, %xmm3		# 4*A
	addsd	%xmm3, %xmm1		# 5*A... no, need 6*A
	# Let me redo: 6*A = A*6
	# Simpler: sub A from sum 6 times? No.
	# 6*A: 
	movsd	%xmm3, %xmm1
	addsd	%xmm3, %xmm3		# 2A
	addsd	%xmm3, %xmm3		# 4A
	addsd	%xmm3, %xmm1		# 5A
	addsd	%xmm3, %xmm1		# 6A
	subsd	%xmm2, %xmm3		# diff = sum - 6*A
	
	# result = A + 0.125 * diff
	mulsd	%xmm2, %xmm0		# 0.125 * diff
	addsd	%xmm1, %xmm2		# A + 0.125*diff
	
	# Store to B[i,j,k]
	lea	rcx, [r15 + r10 + rax + rdx*8]
	movsd	(rcx), %xmm1
	
	inc	rdx
	jmp	.Lk1
.Lk1_end:
	
	inc	r11
	jmp	.Lj1
.Lj1_end:
	
	inc	r9
	jmp	.Li1
.Li1_end:

	# Phase 2: A from B
	# src = r15 (B), dst = r14 (A)
	mov	r8, r13
	dec	r8
	dec	r8
	mov	r9, 1
.Li2:
	cmp	r9, r8
	jg	.Li2_end
	mov	r10, r9
	imul	r10, rbx
	shl	r10, 3

	mov	r11, 1
.Lj2:
	cmp	r11, r8
	jg	.Lj2_end
	mov	rax, r11
	imul	rax, r13
	shl	rax, 3

	mov	rdx, 1
.Lk2:
	cmp	rdx, r8
	jg	.Lk2_end
	lea	rcx, [r15 + r10 + rax + rdx*8]
	movsd	%xmm1, (rcx)
	
	movsd	%xmm2, [rcx - rbx*8]
	movsd	%xmm3, [rcx + rbx*8]
	movsd	%xmm4, [rcx - r13*8]
	movsd	%xmm5, [rcx + r13*8]
	movsd	%xmm6, [rcx - 8]
	movsd	%xmm7, [rcx + 8]
	
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm5
	addsd	%xmm6, %xmm7
	addsd	%xmm2, %xmm4
	addsd	%xmm2, %xmm6
	
	movsd	%xmm3, %xmm1
	addsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	addsd	%xmm3, %xmm1
	subsd	%xmm2, %xmm3
	
	mulsd	%xmm2, %xmm0
	addsd	%xmm1, %xmm2
	
	lea	rcx, [r14 + r10 + rax + rdx*8]
	movsd	(rcx), %xmm1
	
	inc	rdx
	jmp	.Lk2
.Lk2_end:
	
	inc	r11
	jmp	.Lj2
.Lj2_end:
	
	inc	r9
	jmp	.Li2
.Li2_end:

	dec	r12
	jmp	.Louter

.LOuter_end:
	leave
	pop	r10
	pop	r11
	pop	rbx
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	ret

	.section	.rodata
.Lc_0125:
	.double	0.125

	.size	heat3d, .-heat3d
