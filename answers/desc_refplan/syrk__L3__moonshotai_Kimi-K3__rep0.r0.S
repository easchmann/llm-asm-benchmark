	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register allocation:
#   rbx  = m & -4           (callee-saved, saved on entry)
#   r9   = pointer to current row of C (advances by 8*n each row)
#   rdx  = i (row index; C pointer is moved to r9 first)
#   r8   = pointer to row i of A (advances by 8*m each row)
#   r10  = pointer to row j of A (reset to A each i, advances by 8*m)
#   r11  = j (column index)
#   rax  = k (dot-product index)
#   ymm2 = 4-lane dot-product accumulator, ymm3 = temporary
#   xmm0 = alpha, xmm1 = beta (preserved throughout)

syrk:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = m rounded down to multiple of 4

	movq	%rdx, %r9		# r9 = &C[0][0] (row 0 of C)
	xorl	%edx, %edx		# i = 0
	movq	%rcx, %r8		# r8 = &A[0][0] (row i of A)

.Louter:
	cmpq	%rdi, %rdx		# while (i < n)
	jge	.Ldone

	movq	%rcx, %r10		# r10 = &A[0][0] (row j of A)
	xorl	%r11d, %r11d		# j = 0

.Linner:
	# d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator = 0
	xorl	%eax, %eax		# k = 0

.Lvec:
	cmpq	%rbx, %rax		# while (k < m & -4)
	jge	.Lvec_done
	vmovupd	(%r8,%rax,8), %ymm3	# A[i][k..k+3]
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3	# * A[j][k..k+3]
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvec
.Lvec_done:
	# horizontal sum of ymm2 into low element of xmm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# lanes 0+2, 1+3
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	# xmm2 = d (vector part)

.Lscalar:
	cmpq	%rsi, %rax		# while (k < m)
	jge	.Lscalar_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	jmp	.Lscalar
.Lscalar_done:
	# C[i][j] = beta * C[i][j] + alpha * d
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * C[i][j]
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * d
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	# row j of A += m
	addq	$1, %r11		# j++
	cmpq	%rdx, %r11		# while (j <= i)  -- lower triangle
	jle	.Linner

	leaq	(%r9,%rdi,8), %r9	# row of C += n
	leaq	(%r8,%rsi,8), %r8	# row i of A += m
	addq	$1, %rdx		# i++
	jmp	.Louter

.Ldone:
	popq	%rbx
	vzeroupper
	ret

	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
