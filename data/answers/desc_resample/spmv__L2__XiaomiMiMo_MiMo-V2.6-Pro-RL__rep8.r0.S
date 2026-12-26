# ---------------------------------------------------------------------------
#  void spmv(long nrows, long ncols,
#            const long *rowptr, const long *col,
#            const double *val, const double *x,
#            double *y)
#
#  Computes y = M*x for a sparse matrix M in CSR format.
#
#  System V AMD64 ABI:
#    rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x,
#    y = 7th argument (found at 8(%rsp) at function entry)
#
#  Register allocation
#    rdi  = rows still to process
#    rbx  = pointer to rowptr[i]
#    r12  = col base
#    r13  = val base
#    r14  = x base
#    rbp  = pointer y[i] (advances)
#    r10  = running pointer into col
#    r11  = running pointer into val
#    rax  = end pointer (&val[rowptr[i+1]])
#    ymm5/ymm6 = vector accumulators, xmm0 = scalar accumulator
#  All vector instructions are VEX encoded (SSE2/AVX/AVX2 only).
# ---------------------------------------------------------------------------

	.file	"spmv.S"

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %rbp		# y (7th argument)
	movq	%rdx, %rbx		# rowptr
	movq	%rcx, %r12		# col base
	movq	%r8,  %r13		# val base
	movq	%r9,  %r14		# x base

	.p2align 4
.Lrow:
	movq	(%rbx), %rdx		# w0 = rowptr[i]
	leaq	(%r13,%rdx,8), %r11	# &val[w0]
	leaq	(%r12,%rdx,8), %r10	# &col[w0]
	movq	8(%rbx), %rcx		# w1 = rowptr[i+1]
	leaq	(%r13,%rcx,8), %rax	# &val[w1]  (row end)

	vpxor	%xmm0, %xmm0, %xmm0	# scalar sum = +0.0

	movq	%rax, %rdx
	subq	%r11, %rdx		# bytes = 8 * nnz(row)
	cmpq	$32, %rdx
	jb	.Lscalar		# nnz < 4  -> scalar loop does the work

	vpxor	%xmm5, %xmm5, %xmm5	# acc0 = 0 (upper lanes zeroed, too)
	vpxor	%xmm6, %xmm6, %xmm6	# acc1 = 0

	shrq	$6, %rdx		# number of groups of 8 nonzeros
	jz	.Ltail4

	.p2align 4
.Lv8:
	# ---------------- elements k .. k+3 ----------------
	movq	 0(%r10), %rcx
	movq	 8(%r10), %rsi
	movq	16(%r10), %r8
	movq	24(%r10), %r9
	vmovsd	(%r14,%rcx,8), %xmm1
	vmovsd	(%r14,%rsi,8), %xmm2
	vmovsd	(%r14,%r8,8),  %xmm3
	vmovsd	(%r14,%r9,8),  %xmm4
	vunpcklpd %xmm2, %xmm1, %xmm1		# [x0, x1]
	vunpcklpd %xmm4, %xmm3, %xmm3		# [x2, x3]
	vinsertf128 $1, %xmm3, %ymm1, %ymm1	# [x0, x1, x2, x3]
	vmovupd	 0(%r11), %ymm2			# val[k..k+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5

	# ---------------- elements k+4 .. k+7 ----------------
	movq	32(%r10), %rcx
	movq	40(%r10), %rsi
	movq	48(%r10), %r8
	movq	56(%r10), %r9
	vmovsd	(%r14,%rcx,8), %xmm1
	vmovsd	(%r14,%rsi,8), %xmm2
	vmovsd	(%r14,%r8,8),  %xmm3
	vmovsd	(%r14,%r9,8),  %xmm4
	vunpcklpd %xmm2, %xmm1, %xmm1
	vunpcklpd %xmm4, %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm1, %ymm1
	vmovupd	32(%r11), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm6, %ymm6

	addq	$64, %r10
	addq	$64, %r11
	subq	$1, %rdx
	jnz	.Lv8

	.p2align 4
.Ltail4:
	# optional final group of 4 nonzeros
	movq	%rax, %rcx
	subq	%r11, %rcx
	cmpq	$32, %rcx
	jb	.Lreduce

	movq	 0(%r10), %rcx
	movq	 8(%r10), %rsi
	movq	16(%r10), %r8
	movq	24(%r10), %r9
	vmovsd	(%r14,%rcx,8), %xmm1
	vmovsd	(%r14,%rsi,8), %xmm2
	vmovsd	(%r14,%r8,8),  %xmm3
	vmovsd	(%r14,%r9,8),  %xmm4
	vunpcklpd %xmm2, %xmm1, %xmm1
	vunpcklpd %xmm4, %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm1, %ymm1
	vmovupd	 0(%r11), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5

	addq	$32, %r10
	addq	$32, %r11

.Lreduce:
	# horizontal reduction of the vector accumulators into xmm0
	vaddpd	%ymm6, %ymm5, %ymm5
	vextractf128 $1, %ymm5, %xmm1
	vaddpd	%xmm1, %xmm5, %xmm0	# [a0+a2, a1+a3]
	vunpckhpd %xmm0, %xmm0, %xmm1	# both lanes = a1+a3
	vaddsd	%xmm1, %xmm0, %xmm0	# total

.Lscalar:
	cmpq	%rax, %r11
	jae	.Lstore
	movq	(%r10), %rdx
	vmovsd	(%r14,%rdx,8), %xmm1
	vmulsd	(%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r10
	addq	$8, %r11
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm0, (%rbp)		# y[i] = sum (0.0 for empty rows)
	addq	$8, %rbp
	addq	$8, %rbx
	subq	$1, %rdi
	jnz	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
