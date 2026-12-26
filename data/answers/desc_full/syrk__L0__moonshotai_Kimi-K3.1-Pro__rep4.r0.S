	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r12 = n, r13 = m
	# r15 = A base, rbp = A row stride in bytes
	# r14 = C row stride in bytes
	# r8  = current C row, r9 = current A row
	# rbx = i
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rcx, %r15
	movq	%rdx, %r8
	movq	%rcx, %r9
	leaq	0(, %rsi, 8), %rbp
	movq	%rdi, %r14
	shlq	$3, %r14
	xorl	%ebx, %ebx

	# Replicate beta for scaling four doubles at once.
	vbroadcastsd	%xmm1, %ymm1

.Lrow_loop:
	# Scale C[i,0..i] by beta.
	leaq	1(%rbx), %r10		# r10 = i + 1
	movq	%r10, %rax
	andq	$-4, %rax		# vectorized prefix length
	xorl	%r11d, %r11d

.Lscale_vector_test:
	cmpq	%rax, %r11
	jge	.Lscale_scalar_test
	vmovupd	(%r8, %r11, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8, %r11, 8)
	addq	$4, %r11
	jmp	.Lscale_vector_test

.Lscale_scalar_test:
	cmpq	%r10, %r11
	jge	.Lscale_done
	vmovsd	(%r8, %r11, 8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8, %r11, 8)
	incq	%r11
	jmp	.Lscale_scalar_test

.Lscale_done:
	# Process j in increasing order. For each C element, its k updates
	# remain in the original order. Four independent accumulators are
	# used for each group of four consecutive j values.
	movq	%r8, %r10		# destination &C[i,j]
	movq	%r15, %rdi		# A row j
	leaq	1(%rbx), %r11		# number of j values remaining

.Ldot4_test:
	cmpq	$4, %r11
	jl	.Ldot_remainder_test

	# Form pointers to A rows j, j+1, j+2, and j+3.
	movq	%rdi, %rsi
	addq	%rbp, %rsi
	movq	%rsi, %rdx
	addq	%rbp, %rdx
	movq	%rdx, %rcx
	addq	%rbp, %rcx

	vmovsd	0(%r10), %xmm4
	vmovsd	8(%r10), %xmm5
	vmovsd	16(%r10), %xmm6
	vmovsd	24(%r10), %xmm7

	xorl	%eax, %eax		# k = 0
.Ldot4_k_loop:
	cmpq	%r13, %rax
	jge	.Ldot4_store

	# xmm2 = alpha * A[i,k]
	vmovsd	(%r9, %rax, 8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2

	vmulsd	(%rdi, %rax, 8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	vmulsd	(%rsi, %rax, 8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5

	vmulsd	(%rdx, %rax, 8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6

	vmulsd	(%rcx, %rax, 8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7

	incq	%rax
	jmp	.Ldot4_k_loop

.Ldot4_store:
	vmovsd	%xmm4, 0(%r10)
	vmovsd	%xmm5, 8(%r10)
	vmovsd	%xmm6, 16(%r10)
	vmovsd	%xmm7, 24(%r10)

	addq	$32, %r10
	leaq	(%rcx, %rbp), %rdi	# A row j+4
	subq	$4, %r11
	jmp	.Ldot4_test

.Ldot_remainder_test:
	testq	%r11, %r11
	je	.Lrow_done

.Ldot1_loop:
	vmovsd	(%r10), %xmm4
	xorl	%eax, %eax

.Ldot1_k_loop:
	cmpq	%r13, %rax
	jge	.Ldot1_store

	vmovsd	(%r9, %rax, 8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmulsd	(%rdi, %rax, 8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	incq	%rax
	jmp	.Ldot1_k_loop

.Ldot1_store:
	vmovsd	%xmm4, (%r10)
	addq	$8, %r10
	addq	%rbp, %rdi		# next A row
	decq	%r11
	jne	.Ldot1_loop

.Lrow_done:
	addq	%r14, %r8		# next C row
	addq	%rbp, %r9		# next A row
	incq	%rbx
	cmpq	%r12, %rbx
	jne	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
