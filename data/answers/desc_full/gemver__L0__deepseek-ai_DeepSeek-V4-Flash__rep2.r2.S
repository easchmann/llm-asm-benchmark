	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	# Arguments:
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# stack (after pushes): 8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z

	# Save arguments in callee-saved registers
	mov	%rdi, %r15	# n
	mov	%rsi, %r14	# A
	mov	%rdx, %r13	# u1
	mov	%rcx, %r12	# v1
	mov	%r8, %rbx	# u2
	mov	%r9, %rbp	# v2

	# Load stack args
	mov	8(%rsp), %r10	# w
	mov	16(%rsp), %r11	# x
	mov	24(%rsp), %rcx	# y
	mov	32(%rsp), %rdx	# z

	# Store pointers in callee-saved (reuse)
	mov	%r10, %rsi	# w in rsi
	mov	%r11, %rdi	# x in rdi
	mov	%rcx, %r9	# y in r9
	mov	%rdx, %r8	# z in r8

	# ---- Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ----
	xor	%r10, %r10	# i = 0
.L1_outer:
	cmp	%r15, %r10
	jge	.L1_done

	# Load u1[i], u2[i]
	movsd	(%r13,%r10,8), %xmm2
	movsd	(%rbx,%r10,8), %xmm3

	# Row base: A + i*n
	mov	%r10, %rax
	imul	%r15, %rax
	shl	$3, %rax
	add	%r14, %rax	# rax = &A[i*n]

	xor	%r11, %r11	# j = 0
.L1_inner:
	cmp	%r15, %r11
	jge	.L1_next_i

	movsd	(%rax,%r11,8), %xmm4	# A[i*n+j]
	movsd	(%r12,%r11,8), %xmm5	# v1[j]
	movsd	(%rbp,%r11,8), %xmm6	# v2[j]

	mulsd	%xmm5, %xmm2	# u1[i]*v1[j]
	mulsd	%xmm6, %xmm3	# u2[i]*v2[j]
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	movsd	%xmm2, (%rax,%r11,8)

	# Reload u1[i], u2[i] for next iteration
	movsd	(%r13,%r10,8), %xmm2
	movsd	(%rbx,%r10,8), %xmm3

	inc	%r11
	jmp	.L1_inner

.L1_next_i:
	inc	%r10
	jmp	.L1_outer

.L1_done:

	# ---- Phase 2: x[i] += beta * sum_j ( A[j*n+i] * y[j] ) ----
	xor	%r10, %r10	# i = 0
.L2_outer:
	cmp	%r15, %r10
	jge	.L2_done

	xorpd	%xmm4, %xmm4	# sum = 0.0
	xor	%r11, %r11	# j = 0
.L2_inner:
	cmp	%r15, %r11
	jge	.L2_x_update

	# index = j*n + i
	mov	%r11, %rax
	imul	%r15, %rax
	add	%r10, %rax
	movsd	(%r14,%rax,8), %xmm5	# A[j*n+i]
	movsd	(%r9,%r11,8), %xmm6	# y[j]
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4
	inc	%r11
	jmp	.L2_inner

.L2_x_update:
	mulsd	%xmm1, %xmm4	# sum * beta
	movsd	(%rdi,%r10,8), %xmm5	# x[i]
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rdi,%r10,8)
	inc	%r10
	jmp	.L2_outer

.L2_done:

	# ---- Phase 3: x[i] += z[i] ----
	xor	%r10, %r10
.L3_loop:
	cmp	%r15, %r10
	jge	.L3_done
	movsd	(%rdi,%r10,8), %xmm4
	movsd	(%r8,%r10,8), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rdi,%r10,8)
	inc	%r10
	jmp	.L3_loop

.L3_done:

	# ---- Phase 4: w[i] += alpha * sum_j ( A[i*n+j] * x[j] ) ----
	xor	%r10, %r10	# i = 0
.L4_outer:
	cmp	%r15, %r10
	jge	.L4_done

	# Row base: A + i*n
	mov	%r10, %rax
	imul	%r15, %rax
	shl	$3, %rax
	add	%r14, %rax	# rax = &A[i*n]

	xorpd	%xmm4, %xmm4	# sum = 0.0
	xor	%r11, %r11	# j = 0
.L4_inner:
	cmp	%r15, %r11
	jge	.L4_w_update

	movsd	(%rax,%r11,8), %xmm5	# A[i*n+j]
	movsd	(%rdi,%r11,8), %xmm6	# x[j]
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4
	inc	%r11
	jmp	.L4_inner

.L4_w_update:
	mulsd	%xmm0, %xmm4	# sum * alpha
	movsd	(%rsi,%r10,8), %xmm5	# w[i]
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rsi,%r10,8)
	inc	%r10
	jmp	.L4_outer

.L4_done:

	# Restore and return
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size gemver, .-gemver
