	.text
	.globl	trmm
	.type	trmm,@function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$16, %rsp
	movsd	%xmm0, (%rsp)

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	cmpq	$1, %r12
	je	L_done

	movq	$0, %rbx

.L_i_loop:
	movq	%r12, %rax
	decq	%rax
	cmpq	%rbx, %rax
	jge	L_done

	movq	%r12, %r8
	movq	%r13, %r9

	movq	%rbx, %r10
	addq	$1, %r10
	imulq	%r12, %r10
	addq	%rbx, %r10
	salq	$3, %r10
	lea	(%r14)(%r10), %r10
	movq	%r10, -24(%rsp)

	movq	$0, %r11

.L_j_loop:
	cmpq	%r13, %r11
	jge	.L_next_i

	movq	%rbx, %rcx
	imulq	%r13, %rcx
	addq	%r11, %rcx
	salq	$3, %rcx
	lea	(%r15)(%rcx), %rcx

	movsd	(%rcx), %xmm1
	vxorps	%xmm2, %xmm2, %xmm2

	movq	%rbx, %rax
	addq	$1, %rax
	imulq	%r13, %rax
	addq	%r11, %rax
	salq	$3, %rax
	lea	(%r15)(%rax), %rax

	movq	%r11, -40(%rsp)
	movq	$0, %r11

.L_k_loop:
	movq	-24(%rsp), %r10
	cmpq	%r11, %r10
	jge	.L_k_done

	movq	%r11, %rcx
	imulq	%r12, %rcx
	salq	$3, %rcx
	lea	(%r14)(%rcx), %r10
	movsd	(%r10), %xmm3

	movq	%r11, %rcx
	imulq	%r13, %rcx
	salq	$3, %rcx
	lea	(%rax)(%rcx), %r10
	movsd	(%r10), %xmm4

	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$1, %r11
	jmp	.L_k_loop

.L_k_done:
	movsd	(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm1
	movsd	%xmm1, (%rcx)

	movq	-40(%rsp), %r11

.L_next_i:
	addq	$1, %rbx
	jmp	.L_i_loop

L_done:
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rbx
	ret

	.size	trmm, .-trmm
