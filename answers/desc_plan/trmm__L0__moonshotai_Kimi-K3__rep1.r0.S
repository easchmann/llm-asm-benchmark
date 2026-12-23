	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   %rdi = m,  %rsi = n,  %xmm0 = alpha,  %rdx = A,  %rcx = B
#
# Register map after prologue:
#   %ymm0 = {alpha,alpha,alpha,alpha}  (%xmm0 = scalar alpha)
#   %r8   = 8*m      (A row stride, bytes)
#   %r9   = 8*n      (B row stride, bytes)
#   %r13  = 8*(n & ~3)  (vectorized byte length of a row)
#   %rax  = i
#   %r10  = &B[i][0]
#   %r11  = &A[(i+1)*m + i]      (first entry of column i that is used)
#   %r15  = k_count = m-1-i
#   %r14  = r11 + k_count*r8     (A end pointer for the inner loop)
#   %rbx  = byte offset of current column(s) within row i
#   %rbp, %r12 = walking A / B pointers in the inner k loop
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm0		# broadcast alpha to all 4 lanes

	leaq	(,%rdi,8), %r8			# r8  = 8*m
	leaq	(,%rsi,8), %r9			# r9  = 8*n
	movq	%rsi, %r13
	andq	$-4, %r13
	leaq	(,%r13,8), %r13			# r13 = 8*(n & ~3)

	movq	%rcx, %r10			# &B[0][0]
	leaq	(%rdx,%r8), %r11		# &A[1*m + 0]
	xorl	%eax, %eax			# i = 0

.Louter:
	cmpq	%rdi, %rax
	jge	.Ldone

	# k_count = m - 1 - i
	movq	%rdi, %r15
	subq	%rax, %r15
	subq	$1, %r15
	# A end pointer for the inner loop: r14 = r11 + k_count*r8
	movq	%r15, %r14
	imulq	%r8, %r14
	addq	%r11, %r14

	xorl	%ebx, %ebx			# column byte offset = 0

	# ---------- vector blocks: 4 doubles per iteration ----------
	testq	%r13, %r13
	je	.Lscalar_test			# n < 4: nothing to vectorize
.Lvec:
	vmovupd	(%r10,%rbx), %ymm1		# acc = B[i][j..j+3]
	testq	%r15, %r15
	je	.Lvscale			# empty k range: just scale
	movq	%r11, %rbp			# rbp -> A[k][i]
	leaq	(%r10,%rbx), %r12
	addq	%r9, %r12			# r12 -> B[i+1][j] = B[k][j]
.Lvk:
	vbroadcastsd (%rbp), %ymm2		# A[k][i] in all lanes
	vmulpd	(%r12), %ymm2, %ymm3		# A[k][i] * B[k][j..j+3]
	vaddpd	%ymm3, %ymm1, %ymm1		# acc += product
	addq	%r8, %rbp			# next k (A row stride)
	addq	%r9, %r12			# next k (B row stride)
	cmpq	%r14, %rbp
	jb	.Lvk
.Lvscale:
	vmulpd	%ymm0, %ymm1, %ymm1		# acc = alpha * acc
	vmovupd	%ymm1, (%r10,%rbx)		# B[i][j..j+3] = acc
	addq	$32, %rbx
	cmpq	%r13, %rbx
	jb	.Lvec

	# ---------- scalar remainder: one double per iteration ----------
.Lscalar_test:
	cmpq	%r9, %rbx
	jae	.Lnext
.Lscal:
	vmovsd	(%r10,%rbx), %xmm1		# acc = B[i][j]
	testq	%r15, %r15
	je	.Lsscale
	movq	%r11, %rbp			# rbp -> A[k][i]
	leaq	(%r10,%rbx), %r12
	addq	%r9, %r12			# r12 -> B[k][j]
.Lsk:
	vmovsd	(%rbp), %xmm2			# A[k][i]
	vmulsd	(%r12), %xmm2, %xmm2		# A[k][i] * B[k][j]
	vaddsd	%xmm2, %xmm1, %xmm1		# acc += product
	addq	%r8, %rbp
	addq	%r9, %r12
	cmpq	%r14, %rbp
	jb	.Lsk
.Lsscale:
	vmulsd	%xmm0, %xmm1, %xmm1		# acc = alpha * acc
	vmovsd	%xmm1, (%r10,%rbx)		# B[i][j] = acc
	addq	$8, %rbx
	cmpq	%r9, %rbx
	jb	.Lscal

.Lnext:
	addq	%r9, %r10			# r10 -> next row of B
	leaq	8(%r11,%r8), %r11		# r11 += 8*(m+1): next column start
	addq	$1, %rax
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
