	.text
	.globl bicg
	.type bicg, @function
bicg:
	# Load the seventh argument, r, from the stack.
	movq	8(%rsp), %r10

	# r11 = m rounded down to a multiple of four.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Clear s[0..m-1].
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lclear_vector:
	cmpq	%r11, %rax
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vector

.Lclear_scalar:
	cmpq	%rdi, %rax
	jge	.Lclear_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

.Lclear_done:
	testq	%rsi, %rsi
	jle	.Ldone

.Lrow_loop:
	# ymm2 accumulates the dot product; ymm3 contains r[i] in all lanes.
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax

.Lvector_loop:
	cmpq	%r11, %rax
	jge	.Lreduce

	# Load four elements of the current row.
	vmovupd	(%rdx,%rax,8), %ymm4

	# Accumulate A[i][j] * p[j] into the dot product.
	vmovupd	(%r9,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Update s[j] with r[i] * A[i][j].
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rcx,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four vector lanes to a scalar in xmm2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %rax
	jge	.Lrow_done

	vmovsd	(%rdx,%rax,8), %xmm4

	# Add the tail element to the dot product.
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# Update the corresponding tail element of s.
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Lrow_done:
	vmovsd	%xmm2, (%r8)

	# Advance to the next row and the next q/r elements.
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
