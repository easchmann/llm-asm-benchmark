	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# System V AMD64 arguments:
	#   rdi = m                     (long)
	#   rsi = n                     (long)
	#   rdx = const double *A       (n x m, row-major)
	#   rcx = double *s             (m)
	#   r8  = double *q             (n)
	#   r9  = const double *p       (m)
	#   8(%rsp) = const double *r   (n)  (stack arg)

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# After 6 pushes, the stack arg lives at 8 + 6*8 = 56(%rsp)
	movq	56(%rsp), %r15		# r15 = r

	# Register allocation (all callee-saved / reserved):
	#   rbx = m
	#   r10 = n
	#   r13 = A base
	#   r14 = s base
	#   r12 = q base
	#   r15 = r base
	#   r9  = p base (never overwritten)
	movq	%rdi, %rbx		# rbx = m
	movq	%rsi, %r10		# r10 = n
	movq	%rdx, %r13		# r13 = A
	movq	%rcx, %r14		# r14 = s
	movq	%r8,  %r12		# r12 = q

	xorpd	%xmm0, %xmm0

	# -----------------------------------------------------------------
	# Step 1: s[0..m-1] = 0.0
	# -----------------------------------------------------------------
	movq	%r14, %rdx
	movq	%rbx, %rax
Lzero_s:
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	jnz	Lzero_s

	# -----------------------------------------------------------------
	# Step 2: for i = 0 .. n-1
	# -----------------------------------------------------------------
	xorq	%r8, %r8			# i = 0

Louter:
	cmpq	%r8, %r10
	jle	Ldone

	# q[i] = 0.0
	movsd	%xmm0, (%r12,%r8,8)

	# Arow = &A[i*m]
	movq	%r8, %r11
	imulq	%rbx, %r11			# r11 = i*m
	leaq	(%r13,%r11,8), %r11		# r11 = &A[i*m]

	# r[i]
	movsd	(%r15,%r8,8), %xmm2		# xmm2 = r[i]
	movapd	%xmm2, %xmm3
	unpcklpd %xmm3, %xmm3			# xmm3 = [r[i], r[i]]

	# qAcc = 0
	xorpd	%xmm1, %xmm1

	# ---- inner loop over j ----
	xorq	%rcx, %rcx			# j = 0

	# 2-wide loop when m >= 2
	cmpq	$2, %rbx
	jl	Linner_tail

	movq	%rbx, %rdx
	andq	$-2, %rdx			# rdx = m & ~1

Linner2:
	movupd	(%r11,%rcx,8), %xmm4		# xmm4 = A[j],A[j+1]

	# s[j],s[j+1] += r[i] * A[j..]
	movapd	%xmm4, %xmm5
	mulpd	%xmm3, %xmm5
	addpd	%xmm5, (%r14,%rcx,8)

	# qAcc += A[j..] * p[j..]
	movupd	(%r9,%rcx,8), %xmm6
	mulpd	%xmm4, %xmm6
	addpd	%xmm6, %xmm1

	addq	$2, %rcx
	cmpq	%rcx, %rdx
	jg	Linner2

Linner_tail:
	cmpq	%rcx, %rbx
	jle	Linner_done

Linner1:
	movsd	(%r11,%rcx,8), %xmm4		# xmm4 = A[j]

	# s[j] += r[i]*A[j]
	movsd	%xmm4, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, (%r14,%rcx,8)

	# qAcc += A[j]*p[j]
	movsd	(%r9,%rcx,8), %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm1

	incq	%rcx
	cmpq	%rcx, %rbx
	jg	Linner1

Linner_done:
	# horizontal sum of xmm1 = [q0, q1]
	movapd	%xmm1, %xmm4
	unpckhpd %xmm4, %xmm4
	addsd	%xmm4, %xmm1
	movsd	%xmm1, (%r12,%r8,8)		# q[i] = qAcc

	incq	%r8
	jmp	Louter

Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
