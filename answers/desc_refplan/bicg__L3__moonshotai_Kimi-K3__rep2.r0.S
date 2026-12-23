	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	mov	8(%rsp), %r10		# r10 = r (7th argument)
	mov	%rdi, %r11
	and	$-4, %r11		# r11 = m & -4

	# clear s[0..m-1]
	xor	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0
.Ls_vec:
	cmp	%r11, %rax
	jge	.Ls_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Ls_vec
.Ls_scalar:
	cmp	%rdi, %rax
	jge	.Lrow
	movq	$0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Ls_scalar

	# loop over the n rows of A
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2		# ymm2 = dot-product accumulator
	vbroadcastsd	(%r10), %ymm3		# ymm3 = r[i] broadcast
	xor	%eax, %eax			# j = 0

.Lcol_vec:
	cmp	%r11, %rax
	jge	.Lcol_reduce
	vmovupd	(%rdx,%rax,8), %ymm0		# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2		# acc += A[i][j..] * p[j..]
	vmulpd	%ymm3, %ymm0, %ymm1		# A[i][j..] * r[i]
	vaddpd	(%rcx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rax,8)		# s[j..] += A[i][j..] * r[i]
	add	$4, %rax
	jmp	.Lcol_vec

.Lcol_reduce:
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2		# scalar sum in low lane of xmm2

.Lcol_scalar:
	cmp	%rdi, %rax
	jge	.Lrow_end
	vmovsd	(%rdx,%rax,8), %xmm0		# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2		# acc += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm0, %xmm1		# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)		# s[j] += A[i][j] * r[i]
	inc	%rax
	jmp	.Lcol_scalar

.Lrow_end:
	vmovsd	%xmm2, (%r8)			# q[i] = dot(A[i], p)
	add	$8, %r10			# advance r
	add	$8, %r8				# advance q
	lea	(%rdx,%rdi,8), %rdx		# advance A to next row (8*m bytes)
	dec	%rsi
	jnz	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
