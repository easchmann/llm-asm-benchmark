	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Computes B = alpha * A^T * B, where A is unit lower triangular.
# Result row i = alpha * (B[i] + sum_{k=i+1}^{m-1} A[k][i] * B[k]).
# Rows are processed in increasing i; only rows k > i (not yet
# overwritten) are read, so the update can be done in place.
#
# Register allocation:
#   rbx = j (column index), r12 = n & -4 (vector loop bound)
#   r9 = i, r8 = &B[i][0], r11 = k, r10 = &B[k][0], rax = &A[k][i]
#   ymm0 = alpha broadcast, ymm2 = A[k][i] broadcast, ymm3/ymm4 temps
trmm:
	pushq	%rbx
	pushq	%r12

	movq	%rsi, %r12
	andq	$-4, %r12		# r12 = n rounded down to a multiple of 4
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = [alpha, alpha, alpha, alpha]

	xorl	%r9d, %r9d		# i = 0
	movq	%rcx, %r8		# r8 = &B[i][0]

.Li_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	leaq	1(%r9), %r11		# k = i + 1
	leaq	(%r8,%rsi,8), %r10	# r10 = &B[i+1][0]
	movq	%r9, %rax
	imulq	%rdi, %rax		# rax = i*m
	addq	%rdi, %rax		# rax = i*m + m
	addq	%r9, %rax		# rax = (i+1)*m + i
	leaq	(%rdx,%rax,8), %rax	# rax = &A[i+1][i]

.Lk_loop:
	cmpq	%rdi, %r11
	jge	.Lk_done

	vbroadcastsd	(%rax), %ymm2	# ymm2 = A[k][i] x 4

	xorl	%ebx, %ebx		# j = 0
.Lj_vec:
	cmpq	%r12, %rbx
	jge	.Lj_scalar
	vmovupd	(%r8,%rbx,8), %ymm3	# B[i][j..j+3]
	vmovupd	(%r10,%rbx,8), %ymm4	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lj_vec
.Lj_scalar:				# scalar tail, j < n
	cmpq	%rsi, %rbx
	jge	.Lj_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lj_scalar
.Lj_done:
	incq	%r11			# k++
	leaq	(%r10,%rsi,8), %r10	# &B[k+1][0]
	leaq	(%rax,%rdi,8), %rax	# &A[k+1][i]
	jmp	.Lk_loop

.Lk_done:				# scale row i by alpha
	xorl	%ebx, %ebx		# j = 0
.Ls_vec:
	cmpq	%r12, %rbx
	jge	.Ls_scalar
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_vec
.Ls_scalar:				# scalar tail, j < n
	cmpq	%rsi, %rbx
	jge	.Ls_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Ls_scalar
.Ls_done:
	incq	%r9			# i++
	leaq	(%r8,%rsi,8), %r8	# &B[i+1][0]
	jmp	.Li_loop

.Ldone:
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
