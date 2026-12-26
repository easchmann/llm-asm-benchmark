	.text
	.globl cholesky
	.type cholesky, @function
cholesky:
	# long cholesky(long n, double *A)
	# rdi = n
	# rsi = A
	# return in rax

	# We'll use the following strategy:
	# For each column j from 0 to n-1:
	#   1. Compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
	#   2. If d <= 0, return j+1
	#   3. A[j][j] = sqrt(d)
	#   4. For each i from j+1 to n-1:
	#      A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
	#   Return 0 if all columns processed

	# Use scalar approach for clarity
	# Registers:
	# rdi = n
	# rsi = A (base pointer)
	# We'll save rsi since we need it throughout

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r14		# n
	mov	%rsi, %r15		# A

	xor	%eax, %eax		# return 0 if we finish all columns
	mov	%rax, %r12		# j = 0

.LL_j_loop:
	# Check if j >= n
	cmp	%r14, %r12
	jge	.L_done

	# j is in %r12
	# Compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
	
	# First, compute sum of squares of A[j][0..j-1]
	# A[j][k] is at A + (j*n + k)*8
	# We need to iterate k from 0 to j-1
	
	# Let's use a loop for the sum
	mov	%r12, %r13		# r13 = j (upper bound for k, exclusive)
	xor	%rcx, %rcx		# k = 0
	pxor	%xmm0, %xmm0		# sum = 0.0

.LL_sum_sq:
	cmp	%r13, %rcx
	jge	.L_sum_sq_done
	# k = %rcx
	# A[j][k] = *(A + (j*n + k)*8)
	# offset = (r12 * r14 + rcx) * 8
	mov	%r12, %rax
	imul	%r14, %rax		# rax = j * n
	add	%rcx, %rax		# rax = j*n + k
	shl	$3, %rax		# rax = (j*n+k)*8
	add	%r15, %rax		# rax = &A[j][k]
	movsd	(%rax), %xmm1	# xmm1 = A[j][k]
	mulsd	%xmm1, %xmm1	# xmm1 = A[j][k]^2
	addsd	%xmm1, %xmm0	# sum += A[j][k]^2
	inc	%rcx
	jmp	.LL_sum_sq

.L_sum_sq_done:
	# Now d = A[j][j] - sum
	# A[j][j] is at A + (j*n + j)*8
	mov	%r12, %rax
	imul	%r14, %rax
	add	%r12, %rax		# rax = j*n + j
	shl	$3, %rax
	add	%r15, %rax
	movsd	(%rax), %xmm1	# xmm1 = A[j][j]
	subsd	%xmm0, %xmm1	# xmm1 = d = A[j][j] - sum

	# Check if d > 0
	# If d <= 0, return j+1
	ucomisd	%xmm1, %xmm1	# This always sets ZF, so not useful
	# Better: compare d with 0
	movsd	%xmm1, %xmm2
	andpd	%xmm2, %xmm2	# This doesn't help either
	# Use ucomisd with zero
	pxor	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1	# compare xmm1 (d) with 0 (xmm2)
	jbe	.L_not_positive	# if d <= 0 (or unordered), return j+1

	# d > 0, so A[j][j] = sqrt(d)
	sqrtsd	%xmm1, %xmm1	# xmm1 = sqrt(d)
	# Store back to A[j][j]
	mov	%r12, %rax
	imul	%r14, %rax
	add	%r12, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	%xmm1, (%rax)

	# Now process rows i from j+1 to n-1
	# For each i: A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
	# We have A[j][j] in xmm1, let's keep it
	movsd	%xmm1, %xmm2	# save A[j][j] in xmm2

	mov	%r12, %rbx
	inc	%rbx			# i = j+1

.LL_i_loop:
	cmp	%r14, %rbx
	jge	.L_i_loop_done	# if i >= n, done with this column

	# i = %rbx
	# Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]
	# j is in %r12
	mov	%r12, %r13		# r13 = j
	xor	%rcx, %rcx		# k = 0
	pxor	%xmm3, %xmm3		# sum = 0.0

.LL_dot_prod:
	cmp	%r13, %rcx
	jge	.L_dot_prod_done
	# k = %rcx
	# A[i][k] at A + (i*n + k)*8
	# A[j][k] at A + (j*n + k)*8
	mov	%rbx, %rax
	imul	%r14, %rax
	add	%rcx, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	(%rax), %xmm4		# xmm4 = A[i][k]

	mov	%r12, %rax
	imul	%r14, %rax
	add	%rcx, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	(%rax), %xmm5		# xmm5 = A[j][k]

	mulsd	%xmm5, %xmm4		# xmm4 = A[i][k] * A[j][k]
	addsd	%xmm4, %xmm3		# sum += A[i][k]*A[j][k]
	inc	%rcx
	jmp	.LL_dot_prod

.L_dot_prod_done:
	# Now A[i][j] = (A[i][j] - sum) / A[j][j]
	# A[i][j] at A + (i*n + j)*8
	mov	%rbx, %rax
	imul	%r14, %rax
	add	%r12, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	(%rax), %xmm4		# xmm4 = A[i][j]
	subsd	%xmm3, %xmm4		# xmm4 = A[i][j] - sum
	divsd	%xmm2, %xmm4		# xmm4 = (A[i][j] - sum) / A[j][j]
	movsd	%xmm4, (%rax)		# store back

	inc	%rbx
	jmp	.LL_i_loop

.L_i_loop_done:
	# Done with column j, move to next
	inc	%r12
	jmp	.LL_j_loop

.L_not_positive:
	# d <= 0, return j+1
	mov	%r12, %rax
	inc	%rax
	jmp	.L_cleanup

.L_done:
	# All columns processed, return 0
	xor	%eax, %eax

.L_cleanup:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size cholesky, .-cholesky
	.section .note.GNU-stack,"",@progbits
