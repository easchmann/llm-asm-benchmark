# x86-64 LU factorisation with partial pivoting (GNU as, AT&T syntax, System V ABI)
#   long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A (row-major n x n), rdx = ipiv
#
# Register usage:
#   r12 = n                 r13 = A base          r14 = ipiv base
#   r15 = k (column)        rbx = return value    rbp = pivot row p
#   r10 = row stride (8n)   r8  = loop index i    rdi/r9 = element pointers
#   r11 = &A[k][0]          rax = row base        rcx = row p base
#   rdx = inner index j     xmm15 = |.| bit mask
# Only SSE2 scalar instructions are used. No FMA, so rounding matches
# separate multiply and subtract. No calls are made.

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12              # n
	movq	%rsi, %r13              # A
	movq	%rdx, %r14              # ipiv
	xorl	%ebx, %ebx              # result = 0 (no zero pivot yet)

	pcmpeqd	%xmm15, %xmm15
	psrlq	$1, %xmm15              # abs mask: 0x7FFFFFFFFFFFFFFF in each lane

	leaq	(,%r12,8), %r10         # row stride in bytes = 8*n
	xorl	%r15d, %r15d            # k = 0

.Lcol:
	cmpq	%r12, %r15
	jge	.Ldone

	# ---- pivot search: rows k..n-1 of column k ----
	movq	%r15, %rax
	imulq	%r10, %rax
	addq	%r13, %rax              # rax = &A[k][0]
	leaq	(%rax,%r15,8), %r9      # r9  = &A[k][k]
	movsd	(%r9), %xmm0
	andpd	%xmm15, %xmm0           # xmm0 = |A[k][k]| (current max)
	movq	%r15, %rbp              # p = k
	leaq	1(%r15), %r8            # i = k+1
	movq	%r9, %rdi               # rdi tracks &A[i][k]

.Lsearch:
	cmpq	%r12, %r8
	jge	.Lsearch_done
	addq	%r10, %rdi
	movsd	(%rdi), %xmm1
	andpd	%xmm15, %xmm1
	ucomisd	%xmm0, %xmm1            # flags from xmm1 compared with xmm0
	jbe	.Lskip                  # not strictly greater (or unordered): keep first max
	movapd	%xmm1, %xmm0
	movq	%r8, %rbp
.Lskip:
	incq	%r8
	jmp	.Lsearch

.Lsearch_done:
	movq	%rbp, (%r14,%r15,8)     # ipiv[k] = p

	# ---- swap rows k and p (full length) if p != k ----
	cmpq	%r15, %rbp
	je	.Lnoswap
	movq	%rbp, %rcx
	imulq	%r10, %rcx
	addq	%r13, %rcx              # rcx = &A[p][0]
	xorl	%edx, %edx
.Lswap:
	cmpq	%r12, %rdx
	jge	.Lnoswap
	movsd	(%rax,%rdx,8), %xmm1
	movsd	(%rcx,%rdx,8), %xmm2
	movsd	%xmm2, (%rax,%rdx,8)
	movsd	%xmm1, (%rcx,%rdx,8)
	incq	%rdx
	jmp	.Lswap
.Lnoswap:

	# ---- zero pivot check: xmm0 = max |entry| of column k ----
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jne	.Lnonzero
	jp	.Lnonzero               # NaN is treated as nonzero
	# singular column: record first occurrence, skip elimination
	testq	%rbx, %rbx
	jnz	.Lnext_col
	leaq	1(%r15), %rbx           # rbx = k + 1
	jmp	.Lnext_col

.Lnonzero:
	# rax = &A[k][0] (still valid: search and swap did not change it)
	movq	%rax, %r11              # r11 = row k base
	movsd	(%r11,%r15,8), %xmm3    # pivot = A[k][k]

	# ---- for each row i > k: L = A[i][k]/pivot; A[i][j] -= L*A[k][j] ----
	leaq	1(%r15), %r8            # i = k+1
	leaq	(%r11,%r10), %r9        # r9 = &A[i][0]

.Liloop:
	cmpq	%r12, %r8
	jge	.Lnext_col
	movsd	(%r9,%r15,8), %xmm4     # A[i][k]
	divsd	%xmm3, %xmm4            # L = A[i][k] / pivot
	movsd	%xmm4, (%r9,%r15,8)     # store L

	leaq	1(%r15), %rdx           # j = k+1
.Ljloop:
	cmpq	%r12, %rdx
	jge	.Ljend
	movsd	(%r11,%rdx,8), %xmm5    # A[k][j]
	mulsd	%xmm4, %xmm5            # L * A[k][j]
	movsd	(%r9,%rdx,8), %xmm6     # A[i][j]
	subsd	%xmm5, %xmm6            # A[i][j] - L*A[k][j]
	movsd	%xmm6, (%r9,%rdx,8)
	incq	%rdx
	jmp	.Ljloop
.Ljend:
	addq	%r10, %r9
	incq	%r8
	jmp	.Liloop

.Lnext_col:
	incq	%r15
	jmp	.Lcol

.Ldone:
	movq	%rbx, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
