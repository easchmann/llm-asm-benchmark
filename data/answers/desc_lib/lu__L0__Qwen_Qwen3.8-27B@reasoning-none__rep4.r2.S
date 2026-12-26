	.text
	.globl lu
	.type lu, @function

lu:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r11
	movq	%rsi, %r10
	movq	%rdx, %r9

	xorq	%rax, %rax
	movq	%rax, %r12

L_loop_k:
	cmpq	%r11, %r12
	jge	L_done

	movq	%r12, %rbx
	movq	%r12, %r13
	incl	%r13

L_find_p:
	cmpq	%r11, %r13
	jge	L_have_p

	movq	%r13, %r14
	imulq	%r11, %r14
	addq	%r12, %r14
	movsd	(%r10,%r14,8), %xmm1

	movq	%rbx, %r14
	imulq	%r11, %r14
	addq	%r12, %r14
	movsd	(%r10,%r14,8), %xmm2

	movapd	%xmm1, %xmm3
	movdqa	%xmm3, %xmm5
	psrlq	$1, %xmm5
	movapd	%xmm2, %xmm4
	movdqa	%xmm4, %xmm6
	psrlq	$1, %xmm6
	ucomisd	%xmm6, %xmm5
	jnae	L_next_i
	movq	%r13, %rbx
L_next_i:
	incl	%r13
	jmp	L_find_p

L_have_p:
	movq	%rbx, (%r9,%r12,8)

	movq	%rbx, %r14
	imulq	%r11, %r14
	addq	%r12, %r14
	movsd	(%r10,%r14,8), %xmm5
	movapd	%xmm5, %xmm6
	pslldq	$4, %xmm6
	punpcklqdq	%xmm6, %xmm6
	movd	%xmm6, %r14
	testq	%r14, %r14
	jne	L_not_singular

	cmpq	$0, %rax
	jne	L_singular_done
	addq	$1, %r12
	movq	%r12, %rax
L_singular_done:
	jmp	L_update

L_not_singular:
	cmpq	%r12, %rbx
	je	L_no_swap

	xorq	%r13, %r13
L_swap:
	cmpq	%r11, %r13
	jge	L_swap_done

	movq	%r12, %r14
	imulq	%r11, %r14
	addq	%r13, %r14
	movsd	(%r10,%r14,8), %xmm1

	movq	%rbx, %r15
	imulq	%r11, %r15
	addq	%r13, %r15
	movsd	(%r10,%r15,8), %xmm2

	movsd	%xmm2, (%r10,%r14,8)
	movsd	%xmm1, (%r10,%r15,8)

	incl	%r13
	jmp	L_swap

L_swap_done:
L_no_swap:
	movq	%r12, %r14
	imulq	%r11, %r14
	addq	%r12, %r14
	movsd	(%r10,%r14,8), %xmm2

	movq	%r12, %r13
	incl	%r13
L_div:
	cmpq	%r11, %r13
	jge	L_div_done

	movq	%r13, %r14
	imulq	%r11, %r14
	addq	%r12, %r14
	movsd	(%r10,%r14,8), %xmm1
	divsd	%xmm2, %xmm1
	movsd	%xmm1, (%r10,%r14,8)
	incl	%r13
	jmp	L_div

L_div_done:
L_update:
	movq	%r12, %r13
	incl	%r13
L_up_outer:
	cmpq	%r11, %r13
	jge	L_up_done

	movq	%r13, %r14
	imulq	%r11, %r14
	addq	%r12, %r14
	movsd	(%r10,%r14,8), %xmm1

	movq	%r12, %r15
	incl	%r15
L_up_inner:
	cmpq	%r11, %r15
	jge	L_up_next_i

	movq	%r12, %r14
	imulq	%r11, %r14
	addq	%r15, %r14
	movsd	(%r10,%r14,8), %xmm2
	mulsd	%xmm1, %xmm2

	movq	%r13, %r14
	imulq	%r11, %r14
	addq	%r15, %r14
	movsd	(%r10,%r14,8), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%r10,%r14,8)

	incl	%r15
	jmp	L_up_inner

L_up_next_i:
	incl	%r13
	jmp	L_up_outer

L_up_done:
	incl	%r12
	jmp	L_loop_k

L_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size lu, .-lu
	.section .note.GNU-stack,"",@progbits
