	.text
	.globl gemm
	.type gemm, @function
gemm:
	# Args: ni=%rdi, nj=%rsi, nk=%rdx, alpha=%xmm0, beta=%xmm1, C=%rcx, A=%r8, B=%r9
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	
	movq	%rdi, %rbx      # ni
	movq	%rsi, %r12      # nj
	movq	%rdx, %r13      # nk
	movq	%rcx, %r14      # C
	movq	%r8,  %r15      # A
	# %r9 = B, %xmm0 = alpha, %xmm1 = beta
	
	movq	$0, %r11        # i loop counter
.Li_loop:
	cmpq	%rbx, %r11
	je	.Ldone
	
	# r10 = &C[i][0]
	movq	%r11, %rax
	imulq	%r12, %rax
	salq	$3, %rax
	leaq	(%r14, %rax), %r10
	
	# r8 = &A[i][0]
	movq	%r11, %rax
	imulq	%r13, %rax
	salq	$3, %rax
	leaq	(%r15, %rax), %r8
	
	# Scale C[i][*] by beta
	movq	$0, %rax
.Lscale_j:
	cmpq	%r12, %rax
	je	.Lscale_done
	movsd	(%r10), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r10)
	addq	$8, %r10
	incq	%rax
	jmp	.Lscale_j
.Lscale_done:
	
	# k loop
	movq	$0, %rax        # k
.Lk_loop:
	cmpq	%r13, %rax
	je	.Lk_done
	
	# r10 = &C[i][0] (reset)
	movq	%r11, %rdx
	imulq	%r12, %rdx
	salq	$3, %rdx
	leaq	(%r14, %rdx), %r10
	
	# xmm2 = alpha * A[i][k]
	movq	%rax, %rdx
	salq	$3, %rdx
	movsd	(%r8, %rdx), %xmm2
	mulsd	%xmm0, %xmm2
	
	# rdx = &B[k][0]
	movq	%rax, %rdx
	imulq	%r12, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx
	
	# j loop
	movq	$0, %rsi
.Lj_loop:
	cmpq	%r12, %rsi
	je	.Lj_done
	movsd	(%rdx), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	(%r10), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%r10)
	addq	$8, %r10
	addq	$8, %rdx
	incq	%rsi
	jmp	.Lj_loop
.Lj_done:
	
	incq	%rax
	jmp	.Lk_loop
.Lk_done:
	
	incq	%r11
	jmp	.Li_loop
.Ldone:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	
	.section .note.GNU-stack,"",@progbits
