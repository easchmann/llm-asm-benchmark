	.text
	.globl cholesky
	.type cholesky, @function

cholesky:
	# System V ABI: rdi = n, rsi = A
	# Preserve callee-saved registers we use
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp          # align stack

	movq	%rdi, %r15        # r15 = n
	movq	%rsi, %r14        # r14 = A base pointer

	# Outer loop: j = 0 .. n-1
	xorl	%r12d, %r12d      # r12 = j

outer_loop:
	cmpl	%r15d, %r12d
	jge	done_outer

	# Compute address of A[j][j] = base + (j*n + j)*8
	movq	%r12, %rax
	imulq	%r15, %rax        # rax = j*n
	addq	%r12, %rax        # rax = j*n + j
	leaq	(%r14,%rax,8), %r13  # r13 = &A[j][j]

	# d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
	xorpd	%xmm0, %xmm0      # sum = 0.0
	testq	%r12, %r12
	je	no_square_sum

	# Loop k = 0 .. j-1
	xorl	%ebx, %ebx        # k index (use ebx since we need r13 for pointer)
square_loop:
	movq	%r12, %rax
	imulq	%r15, %rax
	addq	%rbx, %rax        # rax = j*n + k
	movsd	(%r14,%rax,8), %xmm1   # xmm1 = A[j][k]
	mulsd	%xmm1, %xmm1      # square
	addsd	%xmm1, %xmm0      # sum += square
	incq	%rbx
	cmpq	%r12, %rbx
	jl	square_loop

no_square_sum:
	# A[j][j] = sqrt(A[j][j] - sum)
	movsd	(%r13), %xmm1     # A[j][j]
	subsd	%xmm0, %xmm1      # d = A[j][j] - sum
	# Check if d > 0
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm1
	jbe	return_j_plus_1    # if not (d > 0), return j+1
	sqrtsd	%xmm1, %xmm2      # sqrt(d)
	movsd	%xmm2, (%r13)     # store back

	# Now loop over rows i = j+1 .. n-1
	movq	%r12, %rbp        # i = j+1 (use rbp since rbx will be k counter)
	incq	%rbp
	cmpq	%r15, %rbp
	jge	next_j            # no rows left

row_loop:
	# Compute A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
	xorpd	%xmm3, %xmm3
	testq	%r12, %r12
	je	no_product_sum

	xorl	%ebx, %ebx        # k index
product_loop:
	# addr_i_k = base + (i*n + k)*8
	movq	%rbp, %rax
	imulq	%r15, %rax
	addq	%rbx, %rax
	movsd	(%r14,%rax,8), %xmm4   # A[i][k]
	# addr_j_k = base + (j*n + k)*8
	movq	%r12, %rax
	imulq	%r15, %rax
	addq	%rbx, %rax
	movsd	(%r14,%rax,8), %xmm5   # A[j][k]
	mulsd	%xmm4, %xmm5      # A[i][k]*A[j][k]
	addsd	%xmm5, %xmm3      # sum += ...
	incq	%rbx
	cmpq	%r12, %rbx
	jl	product_loop

no_product_sum:
	# addr_i_j = base + (i*n + j)*8
	movq	%rbp, %rax
	imulq	%r15, %rax
	addq	%r12, %rax
	movsd	(%r14,%rax,8), %xmm4   # A[i][j]
	subsd	%xmm3, %xmm4      # A[i][j] - sum
	divsd	%xmm2, %xmm4      # divide by A[j][j] (which is sqrt)
	movsd	%xmm4, (%r14,%rax,8)   # store back

	incq	%rbp              # i++
	cmpq	%r15, %rbp
	jl	row_loop

next_j:
	incq	%r12
	jmp	outer_loop

done_outer:
	xorl	%eax, %eax        # return 0
	jmp	cleanup

return_j_plus_1:
	movq	%r12, %rax
	incq	%rax

cleanup:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cholesky, .-cholesky
