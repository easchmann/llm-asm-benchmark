	.text
	.globl	spmv
	.type	spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#  rdi = nrows
#  rsi = ncols   (unused -> scratch)
#  rdx = rowptr
#  rcx = col
#  r8  = val
#  r9  = x
#  8(%rsp) = y   (16(%rsp) after the push below)
spmv:
	pushq	%rbx
	movq	16(%rsp), %r10		# y

	testq	%rdi, %rdi
	jle	.Ldone

	xorq	%r11, %r11		# i = 0
	movq	(%rdx), %rax		# k = rowptr[0]

	.p2align 4
.Lrow:
	movq	8(%rdx,%r11,8), %rbx	# kend = rowptr[i+1]
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm6, %xmm6, %xmm6	# ymm6 = 0 (vector accumulator, upper lanes cleared)

	leaq	-3(%rbx), %rsi		# limit = kend - 3
	cmpq	%rsi, %rax
	jge	.Lvec_done

	.p2align 4
.Lvec:
	vmovdqu	(%rcx,%rax,8), %ymm2		# 4 column indices
	vpcmpeqd %ymm3, %ymm3, %ymm3		# gather mask = all ones
	vxorpd	%ymm4, %ymm4, %ymm4
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4	# x[col[k..k+3]]
	vmovupd	(%r8,%rax,8), %ymm5		# val[k..k+3]
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	addq	$4, %rax
	cmpq	%rsi, %rax
	jl	.Lvec

.Lvec_done:
	# horizontal reduction of ymm6 into xmm1
	vextractf128 $1, %ymm6, %xmm2
	vaddpd	%xmm2, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm1

	# scalar tail
	cmpq	%rbx, %rax
	jge	.Lstore
	.p2align 4
.Ltail:
	movq	(%rcx,%rax,8), %rsi
	vmovsd	(%r8,%rax,8), %xmm2
	vmulsd	(%r9,%rsi,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	incq	%rax
	cmpq	%rbx, %rax
	jl	.Ltail

.Lstore:
	vmovsd	%xmm1, (%r10,%r11,8)
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
