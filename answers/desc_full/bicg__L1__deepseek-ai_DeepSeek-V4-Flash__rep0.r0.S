	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Save callee-saved registers
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp		# keep stack aligned

	# Load parameters
	mov	%rdi, %r13		# m
	mov	%rsi, %r14		# n
	mov	%rdx, %r15		# A
	mov	%rcx, %rbx		# s
	mov	%r8, %r12		# q
	mov	%r9, %r11		# p
	mov	56(%rsp), %r10		# r (7th argument on stack)

	# Zero all s[0..m-1]
	xorps	%xmm0, %xmm0
	xor	%rax, %rax
.Lzero_s:
	cmp	%r13, %rax
	jge	.Lzero_done
	movsd	%xmm0, (%rbx,%rax,8)
	inc	%rax
	jmp	.Lzero_s
.Lzero_done:

	# Main loop over rows i = 0 .. n-1
	xor	%r8d, %r8d		# i = 0
.Lrow_loop:
	cmp	%r14, %r8
	jge	.Ldone

	# Compute q[i] = sum_j A[i][j] * p[j]
	mov	%r8, %rax
	imul	%r13, %rax		# row_offset = i * m
	mov	%rax, %rdx		# save row_offset

	xorpd	%xmm1, %xmm1		# sum = 0.0
	xor	%ecx, %ecx		# j = 0
.Lq_inner:
	cmp	%r13, %rcx
	jge	.Lq_done
	mov	%rdx, %rax
	add	%rcx, %rax		# row_offset + j
	leaq	(%r15,%rax,8), %rsi	# &A[i][j]
	movsd	(%rsi), %xmm2		# A[i][j]
	movsd	(%r11,%rcx,8), %xmm3	# p[j]
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	inc	%rcx
	jmp	.Lq_inner
.Lq_done:
	movsd	%xmm1, (%r12,%r8,8)	# q[i] = sum

	# For each j, do s[j] += r[i] * A[i][j]
	movsd	(%r10,%r8,8), %xmm4	# r[i]
	xor	%ecx, %ecx		# j = 0
.Ls_inner:
	cmp	%r13, %rcx
	jge	.Ls_done
	mov	%rdx, %rax
	add	%rcx, %rax
	leaq	(%r15,%rax,8), %rsi	# &A[i][j]
	movsd	(%rsi), %xmm5		# A[i][j]
	mulsd	%xmm4, %xmm5		# r[i] * A[i][j]
	# s[j] += that
	movsd	(%rbx,%rcx,8), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, (%rbx,%rcx,8)
	inc	%rcx
	jmp	.Ls_inner
.Ls_done:

	inc	%r8			# i++
	jmp	.Lrow_loop

.Ldone:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
