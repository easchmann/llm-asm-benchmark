	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Load the seventh argument, r, from the stack.
	movq	8(%rsp), %r10

	# r11 = m rounded down to a multiple of four.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Clear s[0..m-1].
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lclear_vector_test:
	cmpq	%r11, %rax
	jae	.Lclear_scalar_test
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vector_test

.Lclear_scalar_test:
	cmpq	%rdi, %rax
	jae	.Lrow_start
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar_test

	# rdx points to the current row of A, r10 to r[i], and r8 to q[i].
	# rsi is the number of rows remaining.
.Lrow_start:
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax

.Lrow_vector_test:
	cmpq	%r11, %rax
	jae	.Lreduce_dot

	# Process four columns: update both the dot product and s.
	vmovupd	(%rdx,%rax,8), %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rcx,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector_test

.Lreduce_dot:
	# Horizontal sum of the four lanes of ymm2 into the low lane of xmm2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lrow_scalar_test:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	vmovsd	(%rdx,%rax,8), %xmm4

	# q[i] += A[i*m+j] * p[j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# s[j] += A[i*m+j] * r[i]
	vmulsd	%xmm3, %xmm4, %xmm5
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar_test

.Lrow_done:
	vmovsd	%xmm2, (%r8)

	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jnz	.Lrow_start

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
