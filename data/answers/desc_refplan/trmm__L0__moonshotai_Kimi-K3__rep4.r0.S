	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Register use:
#   r9  = i (row index), r8 = &B[i*n]
#   r11 = k, r10 = &B[k*n], rax = &A[k*m + i] (advances by 8*m per k)
#   rbx = j, r12 = n & -4
#   ymm0 = alpha broadcast, ymm2 = A[k][i] broadcast, ymm3/ymm4 = temps
trmm:
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = alpha in all 4 lanes

	movq	%rsi, %r12
	andq	$-4, %r12			# r12 = n rounded down to a multiple of 4

	xorq	%r9, %r9			# i = 0
	movq	%rcx, %r8			# r8 = &B[0*n]

.Lrow_loop:
	# B[i][*] += A[k][i] * B[k][*] for k = i+1 .. m-1
	leaq	1(%r9), %r11			# k = i + 1
	cmpq	%rdi, %r11
	jge	.Lscale_row			# skip when i+1 >= m (last row)

	leaq	1(%r9), %rax
	imulq	%rdi, %rax			# (i+1)*m
	addq	%r9, %rax			# (i+1)*m + i
	leaq	(%rdx,%rax,8), %rax		# rax = &A[k*m + i]
	leaq	(%r8,%rsi,8), %r10		# r10 = &B[k*n]

.Lk_loop:
	vbroadcastsd	(%rax), %ymm2		# ymm2 = A[k][i] in all 4 lanes
	xorq	%rbx, %rbx			# j = 0
.Lk_vec:
	cmpq	%r12, %rbx
	jae	.Lk_tail
	vmovupd	(%r8,%rbx,8), %ymm3		# B[i][j..j+3]
	vmulpd	(%r10,%rbx,8), %ymm2, %ymm4	# A[k][i] * B[k][j..j+3]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lk_vec
.Lk_tail:
	cmpq	%rsi, %rbx
	jge	.Lk_next
	vmovsd	(%r10,%rbx,8), %xmm3		# B[k][j]
	vmulsd	%xmm2, %xmm3, %xmm3		# A[k][i] * B[k][j]
	vaddsd	(%r8,%rbx,8), %xmm3, %xmm3	# += B[i][j]
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lk_tail
.Lk_next:
	leaq	(%rax,%rdi,8), %rax		# &A[(k+1)*m + i]
	leaq	(%r10,%rsi,8), %r10		# &B[(k+1)*n]
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lk_loop

	# B[i][*] = alpha * B[i][*]
.Lscale_row:
	xorq	%rbx, %rbx			# j = 0
.Ls_vec:
	cmpq	%r12, %rbx
	jae	.Ls_tail
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_vec
.Ls_tail:
	cmpq	%rsi, %rbx
	jge	.Ls_next
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Ls_tail
.Ls_next:
	leaq	(%r8,%rsi,8), %r8		# advance to next row of B
	incq	%r9
	cmpq	%rdi, %r9
	jl	.Lrow_loop

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
