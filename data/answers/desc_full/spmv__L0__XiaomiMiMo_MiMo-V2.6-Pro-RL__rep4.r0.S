	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
#                 r8=val, r9=x, y on the stack at 16(%rbp) after the prologue.
#
# Register allocation during the loop body:
#   rdi = rows still to process
#   r10 = running pointer into rowptr
#   rax = running pointer into y
#   rdx = base of val,  rcx = base of col,  rsi = base of x
#   r8  = running pointer into val,  r9 = running pointer into col
#   r11 = end pointer of the current segment
#   rbx = scratch (column index of the scalar tail)
#   ymm0 = 4-wide vector accumulator, xmm5 = scalar tail accumulator
spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx

	movq	%rdx, %r10		# r10 = rowptr
	movq	%r8, %rdx		# rdx = val
	movq	%r9, %rsi		# rsi = x          (ncols not needed)
	movq	16(%rbp), %rax		# rax = y

	testq	%rdi, %rdi
	jz	.Lret

	.p2align 4
.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator
	vxorpd	%xmm5, %xmm5, %xmm5	# scalar tail accumulator

	movq	(%r10), %r8		# kstart = rowptr[i]
	movq	8(%r10), %r9		# kend   = rowptr[i+1]
	movq	%r9, %r11
	subq	%r8, %r11		# n = kend - kstart
	andq	$-4, %r11		# m = n & ~3
	addq	%r8, %r11		# kEndVec = kstart + m

	leaq	(%rcx,%r8,8), %r9	# &col[kstart]
	leaq	(%rdx,%r8,8), %r8	# &val[kstart]
	leaq	(%rdx,%r11,8), %r11	# &val[kEndVec]

	cmpq	%r11, %r8
	je	.Ltail			# row has no full 4-wide block

	.p2align 4
.Lvloop:
	vmovupd	(%r8), %ymm3		# val[k..k+3]
	vmovupd	(%r9), %ymm2		# col[k..k+3]
	vpcmpeqd %ymm1, %ymm1, %ymm1	# mask = all ones (gather zeroes the mask)
	vgatherqpd %ymm1, (%rsi,%ymm2,8), %ymm4	# x[col[k..k+3]]
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	$32, %r8
	addq	$32, %r9
	cmpq	%r11, %r8
	jb	.Lvloop

.Ltail:
	movq	8(%r10), %r11		# kend
	leaq	(%rdx,%r11,8), %r11	# &val[kend]

	.p2align 4
.Lloop2:
	cmpq	%r11, %r8
	jae	.Lrow_done
	movq	(%r9), %rbx		# col[k]
	vmovsd	(%r8), %xmm3		# val[k]
	vmovsd	(%rsi,%rbx,8), %xmm4	# x[col[k]]
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	addq	$8, %r8
	addq	$8, %r9
	jmp	.Lloop2

.Lrow_done:
	vextractf128 $1, %ymm0, %xmm1	# horizontal sum of ymm0
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0	# add the scalar tail
	vmovsd	%xmm0, (%rax)		# y[i] = s

	addq	$8, %rax
	addq	$8, %r10
	decq	%rdi
	jnz	.Lrow

.Lret:
	popq	%rbx
	popq	%rbp
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
