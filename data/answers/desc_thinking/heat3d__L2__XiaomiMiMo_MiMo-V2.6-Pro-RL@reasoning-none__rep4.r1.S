	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	subq	$128, %rsp

	# constant 0.125
	movabsq	$0x3FC0000000000000, %rax
	movq	%rax, 88(%rsp)
	vbroadcastsd 88(%rsp), %ymm15

	# n, strides
	movq	%rsi, %rbx                   # n
	leaq	(,%rsi,8), %r10              # row_stride = n*8
	movq	%r10, %r11
	imulq	%rsi, %r11                   # plane_stride = n*n*8

	# two passes per tstep (A->B then B->A)
	leaq	(%rdi,%rdi), %r13            # r13 = 2*tsteps
	testq	%r13, %r13
	jle	.Ldone

	movq	%rdx, %r14                   # current src (starts as A)
	movq	%rcx, %r15                   # current dst (starts as B)

.Lpass:
	movq	$1, %r12                     # i
.Li:
	leaq	-2(%rbx), %rax
	cmpq	%rax, %r12
	jg	.Li_end

	# plane offsets for i, i-1, i+1
	movq	%r12, %rcx
	imulq	%r11, %rcx
	movq	%rcx, 8(%rsp)

	movq	%r12, %rcx
	decq	%rcx
	imulq	%r11, %rcx
	movq	%rcx, 16(%rsp)

	movq	%r12, %rcx
	incq	%rcx
	imulq	%r11, %rcx
	movq	%rcx, 24(%rsp)

	movq	$1, %rdi                     # j
.Lj:
	leaq	-2(%rbx), %rax
	cmpq	%rax, %rdi
	jg	.Lj_end

	movq	%rdi, %rcx
	imulq	%r10, %rcx                   # j*row_stride

	movq	8(%rsp), %rax
	addq	%rcx, %rax                   # (i,j,0) byte offset

	# src row i,j
	leaq	(%r14,%rax), %rdx
	movq	%rdx, 32(%rsp)

	# src row i,j-1
	movq	%rdx, %r8
	subq	%r10, %r8
	movq	%r8, 40(%rsp)

	# src row i,j+1
	leaq	(%rdx,%r10), %r8
	movq	%r8, 48(%rsp)

	# src row i-1,j
	movq	16(%rsp), %r8
	addq	%rcx, %r8
	addq	%r14, %r8
	movq	%r8, 56(%rsp)

	# src row i+1,j
	movq	24(%rsp), %r8
	addq	%rcx, %r8
	addq	%r14, %r8
	movq	%r8, 64(%rsp)

	# dst row i,j
	leaq	(%r15,%rax), %r8
	movq	%r8, 72(%rsp)

	movq	$1, %r8                      # k
.Lk:
	leaq	-2(%rbx), %rax
	cmpq	%rax, %r8
	jg	.Lk_end

	leaq	(,%r8,8), %rcx               # k*8

	# Dk
	movq	32(%rsp), %rsi
	vmovsd	(%rsi,%rcx), %xmm0
	vmovsd	-8(%rsi,%rcx), %xmm1
	vmovsd	8(%rsi,%rcx), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	# Dj
	movq	40(%rsp), %rsi
	vmovsd	(%rsi,%rcx), %xmm3
	movq	48(%rsp), %rsi
	vmovsd	(%rsi,%rcx), %xmm4
	vsubsd	%xmm0, %xmm4, %xmm4
	vsubsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm3

	# Di
	movq	56(%rsp), %rsi
	vmovsd	(%rsi,%rcx), %xmm5
	movq	64(%rsp), %rsi
	vmovsd	(%rsi,%rcx), %xmm6
	vsubsd	%xmm0, %xmm6, %xmm6
	vsubsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm6, %xmm5

	# A + 0.125*(Di+Dj+Dk)
	vaddsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2

	movq	72(%rsp), %rsi
	vmovsd	%xmm2, (%rsi,%rcx)

	incq	%r8
	jmp	.Lk
.Lk_end:
	incq	%rdi
	jmp	.Lj
.Lj_end:
	incq	%r12
	jmp	.Li
.Li_end:

	# alternate src/dst for next pass
	xchgq	%r14, %r15
	decq	%r13
	jnz	.Lpass

.Ldone:
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d
