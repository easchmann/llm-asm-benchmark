	.text
	.globl	atax
	.type	atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	push	rbp
	mov	rbp, rsp
	push	r12
	push	r13
	push	r14
	push	r15
	push	r10
	push	r11

	mov	r12, rdi		# r12 = m
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = x
	# r8 = y, r9 = tmp

	# Phase 1: tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j], for i=0..m-1
	mov	r10, 0			# i = 0
	mov	r11, r12		# r11 = m for outer loop check

.phase1_check:
	cmp	r10, r11
	jge	.phase1_done

	# Compute tmp[i]
	mov	rax, r10
	imul	rax, r13		# rax = i * n
	lea	rsi, [r14 + rax*8]	# rsi = &A[i*n]

	xorpd	xmm0, xmm0		# acc = 0.0
	mov	rcx, r13		# rcx = n for inner loop

.phase1_inner:
	test	rcx, rcx
	jle	.phase1_inner_done

	movsd	xmm1, [rsi + rcx*8]	# A[i][j] where j=rcx
	movsd	xmm2, [r15 + rcx*8]	# x[j]
	mulpd	xmm1, xmm2
	addsd	xmm0, xmm1

	dec	rcx
	jmp	.phase1_inner

.phase1_inner_done:
	movsd	[r9 + r10*8], xmm0	# tmp[i] = acc

	inc	r10
	jmp	.phase1_check

.phase1_done:
	# Phase 2: y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i], for j=0..n-1
	mov	r10, 0			# j = 0
	mov	r11, r13		# r11 = n for outer loop check

.phase2_check:
	cmp	r10, r11
	jge	.phase2_done

	xorpd	xmm0, xmm0		# acc = 0.0
	mov	rcx, 0			# i = 0
	mov	r11_save, r12	# save m

.phase2_inner:
	cmp	rcx, r11_save
	jge	.phase2_inner_done

	# A[rcx * n + r10]
	mov	rax, rcx
	imul	rax, r13		# rax = i * n
	lea	rsi, [r14 + rax*8]	# rsi = &A[i*n]
	; A[i][j] = rsi + r10*8
	; tmp[i] = r9 + rcx*8

	movsd	xmm1, [rsi + r10*8]	# A[i][j]
	movsd	xmm2, [r9 + rcx*8]	# tmp[i]
	mulpd	xmm1, xmm2
	addsd	xmm0, xmm1

	inc	rcx
	jmp	.phase2_inner

.phase2_inner_done:
	movsd	[r8 + r10*8], xmm0	# y[j] = acc

	inc	r10
	jmp	.phase2_check

.phase2_done:
	pop	r11
	pop	r10
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	mov	rsp, rbp
	pop	rbp
	ret

	.size	atax, .-atax
	.section .note.GNU-stack,"",@progbits
