	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Register use:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r (from stack)
#   r12 = pointer to current row of A
#   r13 = j (column index), rbx = i (row index)
#   r14 = row stride in bytes (m*8)
#   r15 = m rounded down to even (vector loop bound)
#   xmm14 = accumulator for q[i], xmm15 = broadcast r[i]

bicg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10			# 7th argument: r
	leaq	(,%rdi,8), %r14			# row stride in bytes
	movq	%rdi, %r15
	andq	$-2, %r15			# vector loop bound

	# s[0..m) = 0
	xorl	%r13d, %r13d
	xorpd	%xmm0, %xmm0
.Lzero:
	cmpq	%rdi, %r13
	jge	.Lzero_done
	movsd	%xmm0, (%rcx,%r13,8)
	incq	%r13
	jmp	.Lzero
.Lzero_done:

	xorl	%ebx, %ebx			# i = 0
	movq	%rdx, %r12			# row pointer = A
.Lrow:
	cmpq	%rsi, %rbx
	jge	.Ldone

	movsd	(%r10,%rbx,8), %xmm15		# r[i]
	unpcklpd	%xmm15, %xmm15		# broadcast to both lanes
	xorpd	%xmm14, %xmm14			# q[i] accumulator
	xorl	%r13d, %r13d			# j = 0

	cmpq	%r15, %r13
	jge	.Lvtail
.Lvec:
	movupd	(%r12,%r13,8), %xmm0		# a = A[i][j..j+1]

	# s[j..j+1] += r[i] * a
	movapd	%xmm0, %xmm1
	mulpd	%xmm15, %xmm1
	movupd	(%rcx,%r13,8), %xmm2
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rcx,%r13,8)

	# q[i] += a * p[j..j+1]
	movupd	(%r9,%r13,8), %xmm3
	mulpd	%xmm3, %xmm0
	addpd	%xmm0, %xmm14

	addq	$2, %r13
	cmpq	%r15, %r13
	jl	.Lvec

.Lvtail:
	cmpq	%rdi, %r13
	jge	.Lrow_end
	# single remaining element (m odd)
	movsd	(%r12,%r13,8), %xmm0
	movapd	%xmm0, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	(%rcx,%r13,8), %xmm1
	movsd	%xmm1, (%rcx,%r13,8)

	movsd	(%r9,%r13,8), %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm14

.Lrow_end:
	# horizontal sum of xmm14 into lane 0, store q[i]
	movapd	%xmm14, %xmm0
	unpckhpd	%xmm0, %xmm0
	addsd	%xmm0, %xmm14
	movsd	%xmm14, (%r8,%rbx,8)

	addq	%r14, %r12			# next row
	incq	%rbx
	jmp	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
