	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#   rdi  = n
#   rsi  = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx  = C
#   rcx  = A
#
# Register use inside:
#   rbx  = m & -4           (limit of the 4-wide vector part of k)
#   r9   = pointer to row i of C (advances by 8*n)
#   rdx  = i (row index), reloaded after C is moved to r9
#   r8   = pointer to row i of A (advances by 8*m)
#   r10  = pointer to row j of A (reset to A each i, advances by 8*m)
#   r11  = j
#   rax  = k
#   ymm2 = dot-product accumulator, ymm3 = vector temp
#   xmm0/xmm1 keep alpha/beta, xmm4 = scalar temp for C update

syrk:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = m & -4

	movq	%rdx, %r9		# r9 = C row pointer
	movq	%rcx, %r8		# r8 = &A[0][0] (row i of A)
	xorl	%edx, %edx		# i = 0

.Li_loop:
	cmpq	%rdi, %rdx
	jge	.Ldone

	movq	%rcx, %r10		# r10 = &A[0][0] (row j of A)
	xorl	%r11d, %r11d		# j = 0

.Lj_loop:
	# d = dot(A[i][0..m), A[j][0..m))
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax		# k = 0

.Lk_vec:
	cmpq	%rbx, %rax
	jge	.Lk_vec_done
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lk_vec

.Lk_vec_done:
	# horizontal sum of ymm2 -> low of xmm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lk_scalar:
	cmpq	%rsi, %rax		# k < m ?
	jge	.Ldot_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	jmp	.Lk_scalar

.Ldot_done:
	# C[i][j] = beta * C[i][j] + alpha * d
	vmovsd	(%r9,%r11,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	# row j of A += m
	addq	$1, %r11		# j++
	cmpq	%rdx, %r11		# j <= i ?
	jle	.Lj_loop

	leaq	(%r9,%rdi,8), %r9	# C row += n
	leaq	(%r8,%rsi,8), %r8	# row i of A += m
	addq	$1, %rdx		# i++
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
