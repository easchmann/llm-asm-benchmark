	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load the stack-passed array arguments.
	movq	56(%rsp), %r10		# B
	movq	64(%rsp), %r11		# C
	movq	72(%rsp), %r12		# D

	# Phase 1: tmp = alpha * A * B.
	movq	%r8, %r13		# current tmp row
	movq	%r9, %r14		# current A row
	movq	%rsi, %r8
	shlq	$3, %r8			# 8*nj: tmp and B row stride
	movq	%rsi, %r9
	andq	$-4, %r9		# vectorized portion of nj
	xorl	%ebx, %ebx		# i = 0

.L_p1_row:
	cmpq	%rdi, %rbx
	jge	.L_p1_done

	# Clear the current tmp row.
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm4, %ymm4, %ymm4
.L_p1_zero_vec:
	cmpq	%r9, %rax
	jge	.L_p1_zero_tail
	vmovups	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L_p1_zero_vec

.L_p1_zero_tail:
	cmpq	%rsi, %rax
	jge	.L_p1_k_init
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L_p1_zero_tail

.L_p1_k_init:
	xorl	%ebp, %ebp		# k = 0
	movq	%r10, %r15		# current B row
.L_p1_k_loop:
	cmpq	%rdx, %rbp
	jge	.L_p1_next_row

	# xmm2 = alpha * A[i][k], then broadcast it to all lanes.
	movsd	%xmm0, %xmm2
	mulsd	(%r14,%rbp,8), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		# j = 0
.L_p1_mul_vec:
	cmpq	%r9, %rax
	jge	.L_p1_mul_tail
	vmovups	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovups	(%r13,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovups	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L_p1_mul_vec

.L_p1_mul_tail:
	cmpq	%rsi, %rax
	jge	.L_p1_next_k
	movsd	%xmm2, %xmm4
	mulsd	(%r15,%rax,8), %xmm4
	movsd	(%r13,%rax,8), %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	jmp	.L_p1_mul_tail

.L_p1_next_k:
	incq	%rbp
	addq	%r8, %r15		# next B row
	jmp	.L_p1_k_loop

.L_p1_next_row:
	incq	%rbx
	addq	%r8, %r13		# next tmp row
	leaq	(%r14,%rdx,8), %r14	# next A row
	jmp	.L_p1_row

.L_p1_done:
	# r13 is one row past tmp; recover the original tmp base.
	movq	%rdi, %rax
	imulq	%r8, %rax
	subq	%rax, %r13

	# Phase 2: D = beta * D + tmp * C.
	movq	%rcx, %r8
	shlq	$3, %r8			# 8*nl: C and D row stride
	movq	%rcx, %r9
	andq	$-4, %r9		# vectorized portion of nl
	movq	%r12, %r14		# current D row
	vbroadcastsd	%xmm1, %ymm3
	xorl	%ebx, %ebx		# i = 0

.L_p2_row:
	cmpq	%rdi, %rbx
	jge	.L_p2_done

	# Scale the current D row by beta.
	xorl	%eax, %eax		# l = 0
.L_p2_scale_vec:
	cmpq	%r9, %rax
	jge	.L_p2_scale_tail
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovups	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.L_p2_scale_vec

.L_p2_scale_tail:
	cmpq	%rcx, %rax
	jge	.L_p2_j_init
	movsd	(%r14,%rax,8), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.L_p2_scale_tail

.L_p2_j_init:
	xorl	%ebp, %ebp		# j = 0
	movq	%r11, %r15		# current C row
.L_p2_j_loop:
	cmpq	%rsi, %rbp
	jge	.L_p2_next_row

	# Broadcast tmp[i][j].
	vbroadcastsd	(%r13,%rbp,8), %ymm2
	xorl	%eax, %eax		# l = 0
.L_p2_mul_vec:
	cmpq	%r9, %rax
	jge	.L_p2_mul_tail
	vmovups	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovups	(%r14,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovups	%ymm5, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.L_p2_mul_vec

.L_p2_mul_tail:
	cmpq	%rcx, %rax
	jge	.L_p2_next_j
	movsd	%xmm2, %xmm4
	mulsd	(%r15,%rax,8), %xmm4
	movsd	(%r14,%rax,8), %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, (%r14,%rax,8)
	incq	%rax
	jmp	.L_p2_mul_tail

.L_p2_next_j:
	incq	%rbp
	addq	%r8, %r15		# next C row
	jmp	.L_p2_j_loop

.L_p2_next_row:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	# next tmp row
	addq	%r8, %r14		# next D row
	jmp	.L_p2_row

.L_p2_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
