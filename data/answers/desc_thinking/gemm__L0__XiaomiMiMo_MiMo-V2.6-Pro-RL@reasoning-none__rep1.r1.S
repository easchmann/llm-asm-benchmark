	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	# ni->r12, nj->r13, nk->r14
	# C->rbx, A->rbp, B->r15
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %rbx
	movq	%r8, %rbp
	movq	%r9, %r15

	# Stack: alpha at (%rsp), beta at 8(%rsp)
	subq	$16, %rsp
	movsd	%xmm0, (%rsp)
	movsd	%xmm1, 8(%rsp)

	vbroadcastsd (%rsp), %ymm13	# alpha broadcast
	vbroadcastsd 8(%rsp), %ymm12	# beta broadcast

	xorl	%eax, %eax	# i = 0

.Li:
	cmpq	%r12, %rax
	jge	.Ldone

	# A_row = A + i*nk*8  -> %rdi
	movq	%rax, %rdi
	imulq	%r14, %rdi
	leaq	(%rbp,%rdi,8), %rdi

	# C_row = C + i*nj*8  -> %rsi
	movq	%rax, %rsi
	imulq	%r13, %rsi
	leaq	(%rbx,%rsi,8), %rsi

	# ---- Scale C_row by beta ----
	movq	%rsi, %rdx		# moving C ptr
	movq	%r13, %r8
	shrq	$2, %r8			# vector count = nj/4
	movq	%r13, %r9
	andq	$3, %r9			# tail count = nj%4

	testq	%r8, %r8
	jz	.Lscale_tail

	movq	%r8, %r10
.Lscale_vec:
	vmovups	(%rdx), %ymm0
	vmulpd	%ymm12, %ymm0, %ymm0
	vmovups	%ymm0, (%rdx)
	addq	$32, %rdx
	decq	%r10
	jnz	.Lscale_vec

.Lscale_tail:
	testq	%r9, %r9
	jz	.Lafter_scale
.Lscale_tail_loop:
	movsd	(%rdx), %xmm0
	mulsd	8(%rsp), %xmm0
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%r9
	jnz	.Lscale_tail_loop

.Lafter_scale:
	# ---- Multiply-accumulate: C[i][j] += alpha * A[i][k] * B[k][j] ----
	xorl	%r11d, %r11d		# k = 0

.Lk:
	cmpq	%r14, %r11
	jge	.Lnext_i

	# factor = alpha * A[i][k], broadcast
	movsd	(%rdi,%r11,8), %xmm0
	mulsd	(%rsp), %xmm0
	vbroadcastsd %xmm0, %ymm8

	# B_row = B + k*nj*8  -> %rcx
	movq	%r11, %rcx
	imulq	%r13, %rcx
	leaq	(%r15,%rcx,8), %rcx

	# Reset C moving ptr and j counters
	movq	%rsi, %rdx
	movq	%r13, %r8
	shrq	$2, %r8
	movq	%r13, %r9
	andq	$3, %r9

	testq	%r8, %r8
	jz	.Lj_tail

	movq	%r8, %r10
.Lj_vec:
	vmovups	(%rdx), %ymm0
	vmovups	(%rcx), %ymm1
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovups	%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %rcx
	decq	%r10
	jnz	.Lj_vec

.Lj_tail:
	testq	%r9, %r9
	jz	.Lk_next
.Lj_tail_loop:
	movsd	(%rdx), %xmm0
	movsd	(%rcx), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%r9
	jnz	.Lj_tail_loop

.Lk_next:
	incq	%r11
	jmp	.Lk

.Lnext_i:
	incq	%rax
	jmp	.Li

.Ldone:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm
