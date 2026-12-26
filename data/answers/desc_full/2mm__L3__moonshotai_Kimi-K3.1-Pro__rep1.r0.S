	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve the dimensions and arguments that will be needed throughout.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8, %rbx		# tmp
	movq	%r9, %r11		# current A row
	movq	16(%rbp), %r10		# B

	# ymm8/xmm8 holds alpha in every lane / in its low lane.
	vbroadcastsd	%xmm0, %ymm8
	vxorpd	%ymm10, %ymm10, %ymm10

	movq	%r13, %r8
	andq	$-4, %r8		# nj rounded down to a multiple of 4
	movq	%r13, %rsi
	shlq	$3, %rsi		# nj * sizeof(double)

	movq	%rbx, %rdx		# current tmp row
	xorl	%edi, %edi		# i

	#
	# tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j]
	#
.Ltmp_i_loop:
	# Clear the current tmp row.
	xorl	%eax, %eax		# j
.Ltmp_zero_vector:
	cmpq	%r8, %rax
	jae	.Ltmp_zero_tail
	vmovupd	%ymm10, (%rdx,%rax,8)
	addq	$4, %rax
	jmp	.Ltmp_zero_vector
.Ltmp_zero_tail:
	cmpq	%r13, %rax
	jge	.Ltmp_k_setup
	vmovsd	%xmm10, (%rdx,%rax,8)
	incq	%rax
	jmp	.Ltmp_zero_tail

.Ltmp_k_setup:
	xorl	%ecx, %ecx		# k
	movq	%r10, %r9		# current B row

.Ltmp_k_loop:
	# Form alpha * A[i,k] once, then reuse it across the entire B row.
	vmulsd	(%r11,%rcx,8), %xmm8, %xmm7
	vbroadcastsd	%xmm7, %ymm6
	xorl	%eax, %eax		# j

.Ltmp_j_vector:
	cmpq	%r8, %rax
	jae	.Ltmp_j_tail
	vmovupd	(%rdx,%rax,8), %ymm11
	vmulpd	(%r9,%rax,8), %ymm6, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmovupd	%ymm11, (%rdx,%rax,8)
	addq	$4, %rax
	jmp	.Ltmp_j_vector

.Ltmp_j_tail:
	cmpq	%r13, %rax
	jge	.Ltmp_k_next
	vmovsd	(%rdx,%rax,8), %xmm11
	vmulsd	(%r9,%rax,8), %xmm7, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	vmovsd	%xmm11, (%rdx,%rax,8)
	incq	%rax
	jmp	.Ltmp_j_tail

.Ltmp_k_next:
	incq	%rcx
	addq	%rsi, %r9		# advance B by one row
	cmpq	%r14, %rcx
	jl	.Ltmp_k_loop

	incq	%rdi
	leaq	(%r11,%r14,8), %r11	# next A row
	addq	%rsi, %rdx		# next tmp row
	cmpq	%r12, %rdi
	jl	.Ltmp_i_loop

	#
	# D[i,l] = beta * D[i,l] + sum_j tmp[i,j] * C[j,l]
	#
	movq	24(%rbp), %r10		# C
	movq	32(%rbp), %r11		# current D row
	movq	%rbx, %rdx		# current tmp row
	vbroadcastsd	%xmm1, %ymm9	# beta

	movq	%r15, %r8
	andq	$-4, %r8		# nl rounded down to a multiple of 4
	movq	%r15, %rsi
	shlq	$3, %rsi		# nl * sizeof(double)
	xorl	%edi, %edi		# i

.Ld_i_loop:
	# Scale the current D row by beta.
	xorl	%eax, %eax		# l
.Ld_scale_vector:
	cmpq	%r8, %rax
	jae	.Ld_scale_tail
	vmulpd	(%r11,%rax,8), %ymm9, %ymm11
	vmovupd	%ymm11, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ld_scale_vector
.Ld_scale_tail:
	cmpq	%r15, %rax
	jge	.Ld_j_setup
	vmulsd	(%r11,%rax,8), %xmm9, %xmm11
	vmovsd	%xmm11, (%r11,%rax,8)
	incq	%rax
	jmp	.Ld_scale_tail

.Ld_j_setup:
	xorl	%ecx, %ecx		# j
	movq	%r10, %r9		# current C row

.Ld_j_loop:
	vbroadcastsd	(%rdx,%rcx,8), %ymm6
	xorl	%eax, %eax		# l

.Ld_l_vector:
	cmpq	%r8, %rax
	jae	.Ld_l_tail
	vmovupd	(%r11,%rax,8), %ymm11
	vmulpd	(%r9,%rax,8), %ymm6, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmovupd	%ymm11, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ld_l_vector

.Ld_l_tail:
	cmpq	%r15, %rax
	jge	.Ld_j_next
	vmovsd	(%r11,%rax,8), %xmm11
	vmulsd	(%r9,%rax,8), %xmm6, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	vmovsd	%xmm11, (%r11,%rax,8)
	incq	%rax
	jmp	.Ld_l_tail

.Ld_j_next:
	incq	%rcx
	addq	%rsi, %r9		# advance C by one row
	cmpq	%r13, %rcx
	jl	.Ld_j_loop

	incq	%rdi
	addq	%rsi, %r11		# next D row
	leaq	(%rdx,%r13,8), %rdx	# next tmp row
	cmpq	%r12, %rdi
	jl	.Ld_i_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
