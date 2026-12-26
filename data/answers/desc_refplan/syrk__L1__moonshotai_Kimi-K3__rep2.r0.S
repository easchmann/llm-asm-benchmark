	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#   rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
#
# Only the lower triangle (j <= i) is updated:
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
#
# Register use:
#   rbx = m & -4 (end of 4-wide vector part of a dot product; callee-saved)
#   r9  = &C[i][0], advances by 8*n per row
#   rdx = i (reused after C is copied to r9)
#   r8  = &A[i][0], advances by 8*m per row
#   r10 = &A[j][0], restarted at A for every row, advances by 8*m
#   r11 = j, rax = k
#   ymm2 = vector accumulator, ymm3 = temporary
#   xmm0/xmm1 keep alpha/beta for the whole function

syrk:
	pushq	%rbx
	movq	%rsi, %rbx		# rbx = m & -4
	andq	$-4, %rbx

	movq	%rdx, %r9		# r9 = &C[0][0]
	movq	%rcx, %r8		# r8 = &A[0][0]
	xorl	%edx, %edx		# i = 0

.Lrow:
	movq	%rcx, %r10		# r10 = &A[0][0]
	xorl	%r11d, %r11d		# j = 0

.Lcol:
	# ---- d = sum_k A[i][k] * A[j][k] ----
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator = 0
	xorl	%eax, %eax		# k = 0

.Lvec:					# vector part: k < m&-4, step 4
	cmpq	%rbx, %rax
	jge	.Lvecdone
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvec
.Lvecdone:
	# horizontal sum of ymm2 -> scalar in xmm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Ltail:					# scalar part: k < m
	cmpq	%rsi, %rax
	jge	.Ltaildone
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	jmp	.Ltail
.Ltaildone:

	# ---- C[i][j] = beta*C[i][j] + alpha*d ----
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3	# xmm3 = beta * C[i][j]
	vmulsd	%xmm2, %xmm0, %xmm2		# xmm2 = alpha * d
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10		# next A row j (r10 += 8*m)
	addq	$1, %r11			# j++
	cmpq	%rdx, %r11			# continue while j <= i
	jle	.Lcol

	leaq	(%r9,%rdi,8), %r9		# next C row (r9 += 8*n)
	leaq	(%r8,%rsi,8), %r8		# next A row i (r8 += 8*m)
	addq	$1, %rdx			# i++
	cmpq	%rdi, %rdx			# continue while i < n
	jl	.Lrow

	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk
