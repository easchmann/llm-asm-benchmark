	.globl mm3
	.text

mm3:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	/* Now rsp is at offset 48 from entry */
	/* Stack args at entry: rsp+8 (A), rsp+16 (B), rsp+24 (F), rsp+32 (C), rsp+40 (D), rsp+48 (G) */
	/* After 6 pushes, they are at rsp+8+48 = rsp+56 offset */
	
	/* Save args */
	movq	%rdi, %r12   /* ni */
	movq	%rsi, %r13   /* nj */
	movq	%rdx, %r14   /* nk */
	movq	%rcx, %r15   /* nl */
	
	/* Save rbp for E and rbx for nm, then use r8..r11 as needed */
	pushq	%r8
	pushq	%r9
	
	/* Now rsp is at 64 from entry */
	/* Access stack args at rsp+8+64 = rsp+72 */
	movq	72(%rsp), %rax
	movq	%rax, 0(%rsp)
	movq	80(%rsp), %rax
	movq	%rax, 8(%rsp)
	movq	88(%rsp), %rax
	movq	%rax, 16(%rsp)
	movq	96(%rsp), %rax
	movq	%rax, 24(%rsp)
	movq	104(%rsp), %rax
	movq	%rax, 32(%rsp)
	movq	112(%rsp), %rax
	movq	%rax, 40(%rsp)
	
	popq	%r9
	popq	%r8
	
	/* Save E (arg6) */
	movq	%r9, %rbp
	/* Save nm (from r8 which we saved before pushes) */
	/* Need to restore r8..r11 properly */
	
	/* Actually let's just keep everything in registers we save */
	pushq	%rbp
	pushq	%rbx
	
	/* Now careful with stack */
	/* Let's redo with simpler approach */
	
	/* Save all needed values into callee-saved regs */
	movq	%rdi, %r12   /* ni */
	movq	%rsi, %r13   /* nj */
	movq	%rdx, %r14   /* nk */
	movq	%rcx, %r15   /* nl */
	movq	%r8, %rbx    /* nm */
	movq	%r9, %rbp    /* E */
	
	/* Retrieve stack args - they're at original rsp+8, after 6 pushes we're at rsp-48 from original */
	movq	56(%rsp), %rax
	movq	%rax, 0(%rsp)
	movq	64(%rsp), %rax
	movq	%rax, 8(%rsp)
	movq	72(%rsp), %rax
	movq	%rax, 16(%rsp)
	movq	80(%rsp), %rax
	movq	%rax, 24(%rsp)
	movq	88(%rsp), %rax
	movq	%rax, 32(%rsp)
	movq	96(%rsp), %rax
	movq	%rax, 40(%rsp)
	
	/* Step 1: E = A*B */
	/* Zero E */
	movq	%r12, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx
	movq	%rbp, %rdi
	xorps	%xmm0, %xmm0
	rep stosq
	
	xorl	%r8d, %r8d
.L_i_loop1:
	xorl	%r9d, %r9d
.L_j_loop1:
	xorps	%xmm0, %xmm0
	movq	0(%rsp), %rax
	movq	8(%rsp), %rcx
	
	movq	%r8, %rdx
	imulq	%r14, %rdx
	leaq	(%rax,%rdx,8), %rsi
	
	movq	%r9, %rdx
	leaq	(%rcx,%rdx,8), %rdi
	
	xorl	%r10d, %r10d
.L_k_loop1:
	movsd	(%rsi,%r10,8), %xmm1
	movsd	(%rdi), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%r13, %rdi
	incq	%r10
	cmpq	%r14, %r10
	jl	.L_k_loop1
	
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%r9, %rax
	movsd	%xmm0, (%rbp,%rax,8)
	
	incq	%r9
	cmpq	%r13, %r9
	jl	.L_j_loop1
	incq	%r8
	cmpq	%r12, %r8
	jl	.L_i_loop1
	
	/* Step 2: F = C*D */
	movq	16(%rsp), %r9
	movq	%r13, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	movq	%r9, %rdi
	xorps	%xmm0, %xmm0
	rep stosq
	
	xorl	%r8d, %r8d
.L_i_loop2:
	xorl	%r10d, %r10d
.L_j_loop2:
	xorps	%xmm0, %xmm0
	movq	24(%rsp), %rax
	movq	32(%rsp), %rcx
	
	movq	%r8, %rdx
	imulq	%rbx, %rdx
	leaq	(%rax,%rdx,8), %rsi
	
	movq	%r10, %rdx
	leaq	(%rcx,%rdx,8), %rdi
	
	xorl	%r11d, %r11d
.L_k_loop2:
	movsd	(%rsi,%r11,8), %xmm1
	movsd	(%rdi), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%r15, %rdi
	incq	%r11
	cmpq	%rbx, %r11
	jl	.L_k_loop2
	
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r10, %rax
	movsd	%xmm0, (%r9,%rax,8)
	
	incq	%r10
	cmpq	%r15, %r10
	jl	.L_j_loop2
	incq	%r8
	cmpq	%r13, %r8
	jl	.L_i_loop2
	
	/* Step 3: G = E*F */
	movq	40(%rsp), %rax
	movq	%rax, %rdx
	
	xorl	%r8d, %r8d
.L_i_loop3:
	xorl	%r10d, %r10d
.L_j_loop3:
	xorps	%xmm0, %xmm0
	movq	%r8, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %rsi
	
	movq	16(%rsp), %rdi
	movq	%r10, %rax
	leaq	(%rdi,%rax,8), %rdi
	
	xorl	%r11d, %r11d
.L_k_loop3:
	movsd	(%rsi,%r11,8), %xmm1
	movsd	(%rdi), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%r15, %rdi
	incq	%r11
	cmpq	%r13, %r11
	jl	.L_k_loop3
	
	movq	40(%rsp), %rcx
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r10, %rax
	movsd	%xmm0, (%rcx,%rax,8)
	
	incq	%r10
	cmpq	%r15, %r10
	jl	.L_j_loop3
	incq	%r8
	cmpq	%r12, %r8
	jl	.L_i_loop3
	
	addq	$48, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
