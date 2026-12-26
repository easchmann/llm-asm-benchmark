	.text
	.globl	spmv
	.type	spmv, @function
	.p2align	4
spmv:
	# ---------------------------------------------------------------
	# entry: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val,
	#        r9=x, 8(%rsp)=y
	# ---------------------------------------------------------------
	movq	8(%rsp), %r10		# yp = &y[0]  (before any push!)
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%r8,  %rbx		# constant value base
	movq	%rcx, %r12		# constant col  base
	movq	%r9,  %r13		# constant x    base

	testq	%rdi, %rdi
	jz	.Ldone

	.p2align	4
.Lrow:
	movq	(%rdx), %r11		# s = rowptr[i]
	movq	8(%rdx), %rsi		# e = rowptr[i+1]
	subq	%r11, %rsi		# n = e - s
	leaq	(%rbx,%r11,8), %rax	# vp = &val[s]
	leaq	(%r12,%r11,8), %rcx	# cp = &col[s]
	vxorpd	%ymm0, %ymm0, %ymm0	# acc0 = 0
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1 = 0

	.p2align	4
.Lv8:					# 8 elements per iteration
	cmpq	$8, %rsi
	jl	.Lv4

	vmovdqu	(%rcx), %ymm7		# column indices 0..3
	vpcmpeqd %ymm6, %ymm6, %ymm6	# gather mask = all ones
	vgatherqpd %ymm6, (%r13,%ymm7,8), %ymm2	# x[col[k+i]]
	vmovupd	(%rax), %ymm4		# val[k+i]
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovdqu	32(%rcx), %ymm8		# column indices 4..7
	vpcmpeqd %ymm6, %ymm6, %ymm6	# mask must be restored each time
	vgatherqpd %ymm6, (%r13,%ymm8,8), %ymm3
	vmovupd	32(%rax), %ymm5
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$64, %rax
	addq	$64, %rcx
	subq	$8, %rsi
	jmp	.Lv8

.Lv4:					# one 4-wide chunk
	cmpq	$4, %rsi
	jl	.Ltail_setup

	vmovdqu	(%rcx), %ymm7
	vpcmpeqd %ymm6, %ymm6, %ymm6
	vgatherqpd %ymm6, (%r13,%ymm7,8), %ymm2
	vmovupd	(%rax), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rsi

.Ltail_setup:
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar tail accumulator

.Ltail:					# 0..3 elements
	testq	%rsi, %rsi
	jle	.Lreduce

	movq	(%rcx), %r11		# column index (long)
	vmovsd	(%r13,%r11,8), %xmm7	# x[col[k]]
	vmovsd	(%rax), %xmm8		# val[k]
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6

	addq	$8, %rax
	addq	$8, %rcx
	subq	$1, %rsi
	jmp	.Ltail

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		# 4 partial sums
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0		# 2 partial sums
	vhaddpd	%xmm0, %xmm0, %xmm0		# 1 partial sum
	vaddsd	%xmm6, %xmm0, %xmm0		# + tail
	vmovsd	%xmm0, (%r10)			# y[i] = ...

	addq	$8, %r10			# ++yp
	addq	$8, %rdx			# ++rp
	subq	$1, %rdi
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
