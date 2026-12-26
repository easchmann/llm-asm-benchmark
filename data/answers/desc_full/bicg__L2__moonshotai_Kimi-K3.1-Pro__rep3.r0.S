	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# The seventh argument, r, is passed on the stack.
	mov	8(%rsp), %r10
	push	%rbx

	mov	%rdx, %rax		# rax = pointer to the current row of A
	mov	%rdi, %rbx
	and	$-4, %rbx		# rbx = m rounded down to a multiple of 4

	# Initialize s[0:m] to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%edx, %edx		# j = 0
.Lzero_vector:
	cmp	%rbx, %rdx
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rdx,8)
	add	$4, %rdx
	jmp	.Lzero_vector
.Lzero_tail:
	cmp	%rdi, %rdx
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rdx,8)
	inc	%rdx
	jmp	.Lzero_tail

.Lzero_done:
	xor	%r11d, %r11d		# i = 0

.Lrow_loop:
	# ymm0 accumulates four partial sums for q[i].
	vxorpd	%ymm0, %ymm0, %ymm0
	vbroadcastsd	(%r10,%r11,8), %ymm5	# r[i]
	xor	%edx, %edx		# j = 0

.Lcolumn_vector:
	cmp	%rbx, %rdx
	jae	.Lcolumns_reduced

	vmovupd	(%rax,%rdx,8), %ymm1	# A[i,j:j+4]
	vmovupd	(%r9,%rdx,8), %ymm2	# p[j:j+4]

	# q[i] += A[i,j] * p[j]
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# s[j] += A[i,j] * r[i]
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	(%rcx,%rdx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rdx,8)

	add	$4, %rdx
	jmp	.Lcolumn_vector

.Lcolumns_reduced:
	# Horizontally reduce the four partial sums in ymm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lcolumn_tail:
	cmp	%rdi, %rdx
	jae	.Lrow_done

	vmovsd	(%rax,%rdx,8), %xmm1	# A[i,j]
	vmovsd	(%r9,%rdx,8), %xmm2	# p[j]

	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	# q[i] += A[i,j] * p[j]

	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	(%rcx,%rdx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rdx,8)	# s[j] += A[i,j] * r[i]

	inc	%rdx
	jmp	.Lcolumn_tail

.Lrow_done:
	vmovsd	%xmm0, (%r8,%r11,8)	# Store q[i].
	lea	(%rax,%rdi,8), %rax	# Advance to the next row of A.
	inc	%r11
	cmp	%rsi, %r11
	jb	.Lrow_loop

	vzeroupper
	pop	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
