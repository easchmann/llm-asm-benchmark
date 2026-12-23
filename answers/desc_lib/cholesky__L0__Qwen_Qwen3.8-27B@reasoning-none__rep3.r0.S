	.text
	.globl cholesky
	.type cholesky, @function
cholesky:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$16, %rsp		# align stack to 32 bytes (we pushed 8 regs = 64 bytes, plus rbp=8, so 72; minus 16 = 8 mod 32... let me just not worry about strict alignment since we don't call anything)

	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r14		# r14 = A

	movq	$0, %r12		# r12 = j

L_j_loop:
	cmpq	%r15, %r12
	jge	.L_done

	movq	%r12, %r13		# r13 = j
	# r11 = j*n
	movq	%r13, %r11
	imulq	%r15, %r11		# r11 = j*n

	# d = A[j*n + j]
	lea	(%r14, %r11, 1), %rax	# rax = A + j*n
	addq	%r13, %rax		# rax = A + j*n + j
	movsd	(%rax), %xmm0		# xmm0 = d

	# Inner loop: k = 0 to j-1, d -= A[jn+k]^2
	movq	$0, %r10		# r10 = k
	lea	(%r14, %r11, 1), %rbx	# rbx = A + j*n (base for row j)

L_j_inner:
	cmpq	%r13, %r10
	jge	.L_j_inner_done

	# addr = rbx + k
	# We need double* so offset is k*8
	movsd	(%rbx, %r10, 8), %xmm1	# xmm1 = A[jn+k]
	mulsd	%xmm1, %xmm1		# xmm1 = (A[jn+k])^2
	subsd	%xmm1, %xmm0		# d -= ...
	incl	%r10
	jmp	.L_j_inner

.L_j_inner_done:
	# if !(d > 0.0) return j+1
	ucomisd	$xmm0, %xmm0	# This isn't quite right. Let's check: we want if d <= 0.
	# ucomisd sets flags. d > 0 means CF=0, ZF=0. If d <= 0, then either ZF=1 (d==0) or CF=1 (d<0).
	# So: if d <= 0, return j+1.
	# ucomisd %xmm0, %xmm0 would compare d with d, always equal. Not what we want.
	# We should compare with 0.
	# xorpd %xmm1, %xmm1 to get 0, then ucomisd %xmm1, %xmm0 to check d > 0.
	xorpd	%xmm1, %xmm1		# xmm1 = 0.0
	ucomisd	%xmm1, %xmm0		# compare d with 0
	jbe	.L_return_j_plus_1	# if d <= 0, jump

	# d = sqrt(d)
	sqrtsd	%xmm0, %xmm0

	# Store A[jn+j] = d
	movsd	%xmm0, (%rax)

	# for i = j+1 to n-1:
	movq	%r13, %r10		# r10 = i
	addq	$1, %r10

L_i_loop:
	cmpq	%r15, %r10
	jge	.L_i_done

	# in = i*n
	movq	%r10, %rax
	imulq	%r15, %rax		# rax = i*n
	lea	(%r14, %rax, 1), %rcx	# rcx = A + i*n

	# s = A[in+j]
	movsd	(%rcx, %r13, 8), %xmm1	# xmm1 = s = A[in+j]

	# for k = 0 to j-1: s -= A[in+k] * A[jn+k]
	movq	$0, %r8		# r8 = k
L_k_inner:
	cmpq	%r13, %r8
	jge	.L_k_inner_done

	# A[in+k] is at rcx + k*8
	# A[jn+k] is at rbx + k*8  (rbx still = A + j*n)
	movsd	(%rcx, %r8, 8), %xmm2	# xmm2 = A[in+k]
	movsd	(%rbx, %r8, 8), %xmm3	# xmm3 = A[jn+k]
	mulsd	%xmm3, %xmm2		# xmm2 = A[in+k] * A[jn+k]
	subsd	%xmm2, %xmm1		# s -= ...
	incl	%r8
	jmp	.L_k_inner

.L_k_inner_done:
	# A[in+j] = s / d
	divsd	%xmm0, %xmm1		# xmm1 = s / d
	movsd	%xmm1, (%rcx, %r13, 8)	# store

	incl	%r10
	jmp	.L_i_loop

.L_i_done:
	incl	%r12		# j++
	jmp	.L_j_loop

.L_return_j_plus_1:
	# return j + 1
	movq	%r12, %rax
	addq	$1, %rax
	jmp	.L_ret

.L_done:
	xorl	%eax, %eax

.L_ret:
	addq	$16, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size cholesky, .-cholesky
