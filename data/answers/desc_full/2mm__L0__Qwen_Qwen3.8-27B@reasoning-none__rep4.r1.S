	.text
	.globl mm2
	.type mm2, @function
mm2:
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax

	movq	%rdi,   %rbx
	movq	%rsi,   %r14
	movq	%rdx,   %r13
	movq	%rcx,   %r12
	movsd	(%rsp+16), %xmm0
	movsd	(%rsp+24), %xmm1
	movq	%r8,    %r15
	movq	%r9,    %r11
	movq	64(%rsp), %r10
	movq	72(%rsp), %rcx
	movq	80(%rsp), %rsi

	movq	$0, %rax
.L1_i:
	cmpq	%rbx, %rax
	jge	.L1_end
	movq	%rax, %r9
	imulq	%r13, %r9
	movq	%r9, %r8
	sall	$3, %r8
	leaq	(%r11,%r8), %r8
	movq	$0, %r9
.L1_j:
	cmpq	%r14, %r9
	jge	.L1_next_i
	movq	%rax, %r10
	imulq	%r14, %r10
	addq	%r9, %r10
	movq	%r10, %r10
	sall	$3, %r10
	leaq	(%r15,%r10), %r10
	xorpd	%xmm2, %xmm2
	movq	$0, %r11
.L1_k:
	cmpq	%r13, %r11
	jge	.L1_ke
	movq	%r11, %rax
	sall	$3, %rax
	movsd	(%r8,%rax), %xmm3
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	movq	%rax, %rax
	sall	$3, %rax
	movsd	(%r10,%rax), %xmm4
	mulsd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	%xmm4, %xmm2
	incq	%r11
	jmp	.L1_k
.L1_ke:
	movsd	%xmm2, (%r10)
	incq	%r9
	jmp	.L1_j
.L1_next_i:
	incq	%rax
	jmp	.L1_i
.L1_end:
	movq	$0, %rax
.L2_i:
	cmpq	%rbx, %rax
	jge	.L2_end
	movq	$0, %r9
.L2_j:
	cmpq	%r12, %r9
	jge	.L2_next_i
	movq	%rax, %r10
	imulq	%r12, %r10
	addq	%r9, %r10
	movq	%r10, %r10
	sall	$3, %r10
	leaq	(%rsi,%r10), %r10
	movsd	(%r10), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r10)
	movq	%r10, %rbp
	movq	%rax, %r10
	imulq	%r14, %r10
	movq	%r10, %r10
	sall	$3, %r10
	leaq	(%r15,%r10), %r10
	xorpd	%xmm3, %xmm3
	movq	$0, %r11
.L2_k:
	cmpq	%r14, %r11
	jge	.L2_ke
	movq	%r11, %rax
	sall	$3, %rax
	movsd	(%r10,%rax), %xmm4
	movq	%r11, %rax
	imulq	%r12, %rax
	addq	%r9, %rax
	movq	%rax, %rax
	sall	$3, %rax
	movsd	(%rcx,%rax), %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm3
	incq	%r11
	jmp	.L2_k
.L2_ke:
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%rbp)
	incq	%r9
	jmp	.L2_j
.L2_next_i:
	incq	%rax
	jmp	.L2_i
.L2_end:
	addq	$56, %rsp
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size mm2, .-mm2
