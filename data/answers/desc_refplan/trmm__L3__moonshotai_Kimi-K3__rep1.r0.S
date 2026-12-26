	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Computes B := alpha * A^T * B, A unit lower triangular (diagonal = 1).
# result row i = alpha * (B row i + sum_{k=i+1}^{m-1} A[k][i] * B row k)
# Rows processed in increasing i: rows k > i are still unmodified.
trmm:
	pushq	%rbx
	pushq	%r12

	# ymm0 = alpha broadcast to all four 64-bit lanes
	# (the low lane, i.e. xmm0, still holds alpha for scalar tails)
	vinsertf128	$1, %xmm0, %ymm0, %ymm0
	vmovddup	%ymm0, %ymm0

	# r12 = n rounded down to a multiple of 4 (vector width)
	movq	%rsi, %r12
	andq	$-4, %r12

	xorl	%r9d, %r9d		# r9  = i = 0
	movq	%rcx, %r8		# r8  = &B[i][0]

.Lrow_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	# r10 = &B[i+1][0], r11 = k = i+1
	leaq	(%r8,%rsi,8), %r10
	leaq	1(%r9), %r11

	# rax = &A[i+1][i] = A + 8*((i+1)*m + i)
	movq	%r9, %rax
	imulq	%rdi, %rax		# i*m
	addq	%r9, %rax		# i*m + i
	addq	%rdi, %rax		# (i+1)*m + i
	leaq	(%rdx,%rax,8), %rax

# --- accumulate: B row i += A[k][i] * B row k, for k = i+1 .. m-1 ---
.Lk_loop:
	cmpq	%rdi, %r11
	jge	.Lk_done

	vbroadcastsd	(%rax), %ymm2	# a = A[k][i], all lanes

	xorl	%ebx, %ebx		# j = 0
.Lj_vec:
	cmpq	%r12, %rbx
	jge	.Lj_scalar
	vmovupd	(%r8,%rbx,8), %ymm3
	vmovupd	(%r10,%rbx,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lj_vec
.Lj_scalar:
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
	leaq	(%r10,%rsi,8), %r10	# k-th row of B -> row k+1
	leaq	(%rax,%rdi,8), %rax	# &A[k][i] -> &A[k+1][i]
	incq	%r11
	jmp	.Lk_loop
.Lk_done:

# --- scale row i by alpha ---
	xorl	%ebx, %ebx		# j = 0
.Ls_vec:
	cmpq	%r12, %rbx
	jge	.Ls_scalar
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_vec
.Ls_scalar:
	cmpq	%rsi, %rbx
	jge	.Ls_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Ls_scalar
.Ls_done:
	leaq	(%r8,%rsi,8), %r8	# advance to B row i+1
	incq	%r9
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
