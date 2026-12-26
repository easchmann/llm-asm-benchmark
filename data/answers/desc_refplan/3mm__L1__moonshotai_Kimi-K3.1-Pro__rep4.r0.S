	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* E = A * B: ni x nk times nk x nj. */
	movq	%r9, %r13
	movq	56(%rsp), %r14
	movq	64(%rsp), %r12
	movq	%rsi, %r10
	andq	$-4, %r10
	leaq	(, %rsi, 8), %r11
	xorl	%ebx, %ebx

.Lpe_row_loop:
	cmpq	%rdi, %rbx
	jge	.Lpe_done
	movq	%r12, %r15

	/* Clear the current output row. */
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
.Lpe_zero_vector:
	cmpq	%r10, %rax
	jge	.Lpe_zero_scalar
	vmovupd	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lpe_zero_vector
.Lpe_zero_scalar:
	cmpq	%rsi, %rax
	jge	.Lpe_zero_done
	movq	$0, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lpe_zero_scalar
.Lpe_zero_done:

	xorl	%ebp, %ebp
.Lpe_k_loop:
	cmpq	%rdx, %rbp
	jge	.Lpe_next_row
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax

.Lpe_j_vector:
	cmpq	%r10, %rax
	jge	.Lpe_j_scalar
	vmovupd	(%r15, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13, %rax, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lpe_j_vector

.Lpe_j_scalar:
	cmpq	%rsi, %rax
	jge	.Lpe_k_next
	vmovsd	(%r15, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lpe_j_scalar

.Lpe_k_next:
	addq	%r11, %r15
	incq	%rbp
	jmp	.Lpe_k_loop

.Lpe_next_row:
	addq	%r11, %r13
	leaq	(, %rdx, 8), %rax
	addq	%rax, %r14
	incq	%rbx
	jmp	.Lpe_row_loop
.Lpe_done:

	/* F = C * D: nj x nm times nm x nl. */
	movq	72(%rsp), %r13
	movq	80(%rsp), %r14
	movq	88(%rsp), %r12
	movq	%rcx, %r10
	andq	$-4, %r10
	leaq	(, %rcx, 8), %r11
	xorl	%ebx, %ebx

.Lpf_row_loop:
	cmpq	%rsi, %rbx
	jge	.Lpf_done
	movq	%r12, %r15

	/* Clear the current output row. */
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
.Lpf_zero_vector:
	cmpq	%r10, %rax
	jge	.Lpf_zero_scalar
	vmovupd	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lpf_zero_vector
.Lpf_zero_scalar:
	cmpq	%rcx, %rax
	jge	.Lpf_zero_done
	movq	$0, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lpf_zero_scalar
.Lpf_zero_done:

	xorl	%ebp, %ebp
.Lpf_k_loop:
	cmpq	%r8, %rbp
	jge	.Lpf_next_row
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax

.Lpf_j_vector:
	cmpq	%r10, %rax
	jge	.Lpf_j_scalar
	vmovupd	(%r15, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13, %rax, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lpf_j_vector

.Lpf_j_scalar:
	cmpq	%rcx, %rax
	jge	.Lpf_k_next
	vmovsd	(%r15, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lpf_j_scalar

.Lpf_k_next:
	addq	%r11, %r15
	incq	%rbp
	jmp	.Lpf_k_loop

.Lpf_next_row:
	addq	%r11, %r13
	leaq	(, %r8, 8), %rax
	addq	%rax, %r14
	incq	%rbx
	jmp	.Lpf_row_loop
.Lpf_done:

	/* G = E * F: ni x nj times nj x nl. */
	movq	96(%rsp), %r13
	movq	%r9, %r14
	movq	72(%rsp), %r12
	movq	%rcx, %r10
	andq	$-4, %r10
	leaq	(, %rcx, 8), %r11
	xorl	%ebx, %ebx

.Lpg_row_loop:
	cmpq	%rdi, %rbx
	jge	.Lpg_done
	movq	%r12, %r15

	/* Clear the current output row. */
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
.Lpg_zero_vector:
	cmpq	%r10, %rax
	jge	.Lpg_zero_scalar
	vmovupd	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lpg_zero_vector
.Lpg_zero_scalar:
	cmpq	%rcx, %rax
	jge	.Lpg_zero_done
	movq	$0, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lpg_zero_scalar
.Lpg_zero_done:

	xorl	%ebp, %ebp
.Lpg_k_loop:
	cmpq	%rsi, %rbp
	jge	.Lpg_next_row
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax

.Lpg_j_vector:
	cmpq	%r10, %rax
	jge	.Lpg_j_scalar
	vmovupd	(%r15, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13, %rax, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lpg_j_vector

.Lpg_j_scalar:
	cmpq	%rcx, %rax
	jge	.Lpg_k_next
	vmovsd	(%r15, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lpg_j_scalar

.Lpg_k_next:
	addq	%r11, %r15
	incq	%rbp
	jmp	.Lpg_k_loop

.Lpg_next_row:
	addq	%r11, %r13
	leaq	(, %rsi, 8), %rax
	addq	%rax, %r14
	incq	%rbx
	jmp	.Lpg_row_loop
.Lpg_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
