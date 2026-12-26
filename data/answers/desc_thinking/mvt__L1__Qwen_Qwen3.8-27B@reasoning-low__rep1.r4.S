	.text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments into callee-saved registers
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1 (advancing pointer)
	movq	%rdx, %r14		# r14 = x2 (advancing pointer)
	movq	%rcx, %r15		# r15 = y_1 (base)
	movq	%r8,  %rbx		# rbx = y_2 (base)
	# r9 = A (base)

	# Compute row stride in bytes: n * 8
	movq	%r12, %r11
	salq	$3, %r11		# r11 = n * 8

	# ===== Pass 1: x1[i] += sum_j A[i][j] * y_1[j] =====
	movq	%r9, %rax		# rax = row pointer (starts at A[0][0])
	movq	$0, %r10		# r10 = outer loop counter i
.Lp1:
	cmpq	%r12, %r10
	jge	.Lp1e
	leaq	(%rax, %r11), %r8	# r8 = end of current row
	movq	%r15, %rcx		# rcx = y_1 pointer
	xorpd	%xmm0, %xmm0		# accumulator = 0
.Lp1i:
	cmpq	%r8, %rax
	jge	.Lp1ie
	movsd	(%rax), %xmm1
	mulsd	(%rcx), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rax
	addq	$8, %rcx
	jmp	.Lp1i
.Lp1ie:
	addsd	(%r13), %xmm0		# x1[i] += sum
	movsd	%xmm0, (%r13)
	addq	$8, %r13		# advance x1 pointer
	# rax already points to next row start (advanced n*8 in inner loop)
	incq	%r10
	jmp	.Lp1
.Lp1e:

	# ===== Pass 2: x2[i] += sum_j A[j][i] * y_2[j] =====
	movq	%r9, %rax		# rax = column base (starts at A[0][0])
	movq	$0, %r10		# r10 = outer loop counter i
.Lp2:
	cmpq	%r12, %r10
	jge	.Lp2e
	movq	%rax, %rsi		# rsi = A element pointer (A[0][i])
	movq	%rbx, %rcx		# rcx = y_2 pointer
	movq	%r12, %r8		# r8 = inner counter (counting down)
	xorpd	%xmm0, %xmm0		# accumulator = 0
.Lp2i:
	testq	%r8, %r8
	jle	.Lp2ie
	movsd	(%rsi), %xmm1
	mulsd	(%rcx), %xmm1
	addsd	%xmm1, %xmm0
	addq	%r11, %rsi		# advance by stride (next row, same column)
	addq	$8, %rcx		# advance y_2 pointer
	decq	%r8
	jmp	.Lp2i
.Lp2ie:
	addsd	(%r14), %xmm0		# x2[i] += sum
	movsd	%xmm0, (%r14)
	addq	$8, %r14		# advance x2 pointer
	addq	$8, %rax		# advance to next column base (A[0][i+1])
	incq	%r10
	jmp	.Lp2
.Lp2e:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size mvt, .-mvt
