#
# void spmv(long nrows, long ncols,
#           const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR SpMV:  y[i] = sum_k val[k] * x[col[k]],  k = rowptr[i] .. rowptr[i+1]-1
#
# System V AMD64 ABI:  rdi=nrows rsi=ncols rdx=rowptr rcx=col r8=val r9=x,
#                      y = 8(%rsp) on entry.
#
	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 5
spmv:
	movq	8(%rsp), %r11		# r11 = y pointer (7th argument)

	# fix up the arguments into registers that survive the whole run
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	movq	%rdx, %r10
	leaq	(%r10,%rdi,8), %r10	# r10 = rowptr + 8*nrows  (end of row loop)
	movq	%r8,  %rsi		# rsi = val
	movq	%r9,  %r8		# r8  = x
	movq	%rdx, %r9		# r9  = &rowptr[i]
	movq	%rcx, %rdi		# rdi = col

	.p2align 5
.Lrow_loop:
	cmpq	%r10, %r9
	jae	.Ldone			# finished all rows

	movq	(%r9), %rax		# k    = rowptr[i]
	addq	$8, %r9
	movq	(%r9), %rdx		# kend = rowptr[i+1]

	xorpd	%xmm0, %xmm0		# s = 0.0

	movq	%rdx, %rcx
	subq	%rax, %rcx		# rcx = kend - k  (row length)
	cmpq	$4, %rcx
	jb	.Ltail			# short row -> scalar tail only

	andq	$-4, %rcx		# round the length down to a multiple of 4
	addq	%rax, %rcx		# rcx = kend4 (end of the 4-wide loop)

	xorpd	%xmm1, %xmm1
	xorpd	%xmm2, %xmm2
	xorpd	%xmm3, %xmm3

	.p2align 5
.Lloop4:
	# four independent gather indices
	movq	(%rdi,%rax,8),  %rbx
	movq	8(%rdi,%rax,8), %rbp
	movq	16(%rdi,%rax,8),%r12
	movq	24(%rdi,%rax,8),%r13

	# four independent x loads (issue them ahead of the multiplies)
	movsd	(%r8,%rbx,8),  %xmm4
	movsd	(%r8,%rbp,8),  %xmm5
	movsd	(%r8,%r12,8),  %xmm6
	movsd	(%r8,%r13,8),  %xmm7

	mulsd	(%rsi,%rax,8),  %xmm4
	mulsd	8(%rsi,%rax,8), %xmm5
	mulsd	16(%rsi,%rax,8),%xmm6
	mulsd	24(%rsi,%rax,8),%xmm7

	addq	$4, %rax
	addsd	%xmm4, %xmm0		# 4 accumulators break the add chain
	addsd	%xmm5, %xmm1
	addsd	%xmm6, %xmm2
	addsd	%xmm7, %xmm3

	cmpq	%rcx, %rax
	jb	.Lloop4

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0

	.p2align 4
.Ltail:
	cmpq	%rdx, %rax
	jae	.Lstore
.Ltail_loop:
	movq	(%rdi,%rax,8), %rbx
	movsd	(%r8,%rbx,8),  %xmm4
	mulsd	(%rsi,%rax,8), %xmm4
	addsd	%xmm4, %xmm0
	addq	$1, %rax
	cmpq	%rdx, %rax
	jb	.Ltail_loop

.Lstore:
	movsd	%xmm0, (%r11)
	addq	$8, %r11
	jmp	.Lrow_loop

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
