# ----------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V AMD64:  m=rdi  n=rsi  alpha=xmm0  A=rdx  B=rcx
#
# Register allocation (note: the original plan's single A pointer could
# not be advanced both by 8*m inside the k loop and by 8*(m+1) between
# rows, so r13 is used as an extra callee-saved register that keeps
# &A[i][i]; the running pointer rax starts at r13+8*m for each row):
#
#   rdi  = m                     rsi = n
#   rdx  = A base (entry)        rcx = B base (entry)
#   r8   = &B[i][0]  (row i of B)
#   r10  = &B[k][0]  (row k of B, inside k loop)
#   r13  = &A[i][i]              rax = &A[k][i] (inside k loop)
#   r9   = i                     r11 = k
#   rbx  = j (column index)      r12 = n & ~3 (vector limit)
#   ymm0 = alpha broadcast       ymm2 = A[k][i] broadcast
#   ymm3, ymm4 = temporaries
#
# A is unit lower triangular: for row i only A[k][i], k>i, is read;
# the diagonal is 1 and entries k<=i are ignored.
# ----------------------------------------------------------------------

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	# ymm0 <- [alpha, alpha, alpha, alpha]
	vmovddup	%xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	movq	%rcx, %r8		# r8 = &B[0][0]
	xorl	%r9d, %r9d		# i = 0
	movq	%rdx, %r13		# r13 = &A[i][i] = A
	movq	%rsi, %r12
	andq	$-4, %r12		# r12 = n & ~3

	# ---------------- row loop ----------------
.Lrow:
	leaq	(%r13, %rdi, 8), %rax	# rax = &A[i+1][i]  (first k)
	leaq	1(%r9), %r11		# r11 = k = i+1
	leaq	(%r8, %rsi, 8), %r10	# r10 = &B[i+1][0]
	cmpq	%rdi, %r11
	jge	.Lscale			# i == m-1: nothing to accumulate

	# ---------------- k loop ----------------
.Lk:
	vbroadcastsd	(%rax), %ymm2		# ymm2 = A[k][i]

	xorl	%ebx, %ebx			# j = 0
	testq	%r12, %r12
	jz	.Lktail

	# vector part: B[i][j..j+3] += A[k][i] * B[k][j..j+3]
.Lkvec:
	vmovupd	(%r8, %rbx, 8), %ymm3
	vmovupd	(%r10, %rbx, 8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8, %rbx, 8)
	addq	$4, %rbx
	cmpq	%r12, %rbx
	jl	.Lkvec

	# scalar tail: j = n&~3 .. n-1
.Lktail:
	cmpq	%rsi, %rbx
	jge	.Lknext
	vmovsd	(%r8, %rbx, 8), %xmm3
	vmovsd	(%r10, %rbx, 8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8, %rbx, 8)
	addq	$1, %rbx
	jmp	.Lktail

.Lknext:
	addq	$1, %r11			# next k
	leaq	(%rax, %rdi, 8), %rax		# &A[k][i]  += 8*m
	leaq	(%r10, %rsi, 8), %r10		# &B[k][0]  += 8*n
	cmpq	%rdi, %r11
	jl	.Lk

	# ---------------- scale row i by alpha ----------------
.Lscale:
	xorl	%ebx, %ebx			# j = 0
	testq	%r12, %r12
	jz	.Lstail

.Lsvec:
	vmovupd	(%r8, %rbx, 8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8, %rbx, 8)
	addq	$4, %rbx
	cmpq	%r12, %rbx
	jl	.Lsvec

.Lstail:
	cmpq	%rsi, %rbx
	jge	.Lnextrow
	vmovsd	(%r8, %rbx, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8, %rbx, 8)
	addq	$1, %rbx
	jmp	.Lstail

	# ---------------- next row ----------------
.Lnextrow:
	addq	$1, %r9				# i++
	leaq	(%r8, %rsi, 8), %r8		# &B[i][0]  += 8*n
	leaq	(%r13, %rdi, 8), %r13		# &A[i][i]  += 8*m
	addq	$8, %r13			#            + 8
	cmpq	%rdi, %r9
	jl	.Lrow

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
