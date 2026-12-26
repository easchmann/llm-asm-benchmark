	.text
	.globl	syrk
	.type	syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
# C is n x n row-major, A is n x m row-major.
# Updates only the lower triangle (j <= i): C[i][j] = beta*C[i][j] + alpha*dot(A[i],A[j]).
syrk:
	pushq	%rbx
	movq	%rsi, %rbx		# rbx = m
	andq	$-4, %rbx		# rbx = m & -4  (vectorized length)
	movq	%rdx, %r9		# r9 = &C[0][0] (current C row, advances by 8*n)
	movq	%rcx, %r8		# r8 = &A[0][0] (current A row i, advances by 8*m)
	xorl	%edx, %edx		# rdx = i = 0 (rdx reused after saving C)
.Louter_i:
	cmpq	%rdi, %rdx		# while (i < n)
	jge	.Ldone
	movq	%rcx, %r10		# r10 = &A[0][0] (current A row j)
	xorl	%r11d, %r11d		# r11 = j = 0
.Linner_j:
	cmpq	%rdx, %r11		# while (j <= i)
	jg	.Lnext_i

	# ---- dot product d = sum_k A[i][k] * A[j][k] ----
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = 4-lane accumulator
	xorl	%eax, %eax		# rax = k = 0
.Ldot_vec:
	cmpq	%rbx, %rax		# while (k < (m & -4))
	jge	.Ldot_reduce
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Ldot_vec
.Ldot_reduce:
	vextractf128 $1, %ymm2, %xmm3	# fold 256 -> 128
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	# fold 128 -> scalar in low double
.Ldot_scalar:
	cmpq	%rsi, %rax		# while (k < m)
	jge	.Lstore
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Ldot_scalar

.Lstore:
	# C[i][j] = beta * C[i][j] + alpha * d
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * C[i][j]
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * d
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	incq	%r11			# j++
	leaq	(%r10,%rsi,8), %r10	# A row j pointer += m
	jmp	.Linner_j

.Lnext_i:
	incq	%rdx			# i++
	leaq	(%r8,%rsi,8), %r8	# A row i pointer += m
	leaq	(%r9,%rdi,8), %r9	# C row pointer += n
	jmp	.Louter_i

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
