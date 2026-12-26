	.text
	.globl	gesummv
	.type	gesummv, @function

	.p2align 4
gesummv:
	# ------------------------------------------------------------------
	# System V AMD64 arguments:
	#   rdi  = n          (long)
	#   xmm0 = alpha      (double)
	#   xmm1 = beta       (double)
	#   rsi  = A          (const double *)  n x n, row major
	#   rdx  = B          (const double *)  n x n, row major
	#   rcx  = tmp        (double *)        scratch
	#   r8   = x          (const double *)  n elements
	#   r9   = y          (double *)        n elements, output
	#
	# Per row i:
	#   tmp[i] = sum_j A[i][j]*x[j]
	#   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
	#
	# Strategy: for each row, compute the A-row and B-row dot products
	# with x.  Each dot product does up to 7 scalar columns first (n
	# mod 8) followed by AVX2 8-wide chunks with two YMM accumulators.
	# ------------------------------------------------------------------
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n  (columns per row)
	leaq	(,%rdi,8), %r13		# r13 = 8*n = row stride in bytes
	movq	%rdi, %r14		# r14 = number of rows remaining
	movq	%rsi, %rbp		# rbp = &A[i][0] (current row)
	movq	%rdx, %rbx		# rbx = &B[i][0] (current row)
	movq	%rcx, %r11		# r11 = &tmp[i]
	movq	%r8,  %r15		# r15 = &x[0]
	movq	%r9,  %r10		# r10 = &y[i]   (r10 never used elsewhere)

	vmovapd	%xmm0, %xmm12		# xmm12 = alpha (kept for whole run)
	vmovapd	%xmm1, %xmm13		# xmm13 = beta

.Lrow:
	# ---------------- tmp[i] = sum_j A[i][j]*x[j] ---------------------
	movq	%rbp, %rsi		# walk over A row
	movq	%r15, %rdi		# walk over x
	movq	%r12, %rcx		# column counter
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1

	movq	%rcx, %rax
	andq	$7, %rax		# scalar tail length (n mod 8)
	jz	.La_vec
.La_scalar:
	vmovsd	(%rsi), %xmm2
	vmulsd	(%rdi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rax
	jnz	.La_scalar
.La_vec:
	shrq	$3, %rcx		# main count (n / 8)
	jz	.La_reduce
.La_vloop:
	vmovupd	0(%rsi),  %ymm2
	vmovupd	32(%rsi), %ymm3
	vmulpd	0(%rdi),  %ymm2, %ymm2
	vmulpd	32(%rdi), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %rsi
	addq	$64, %rdi
	decq	%rcx
	jnz	.La_vloop
.La_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# low double holds the total
	vmovsd	%xmm0, (%r11)		# tmp[i] = ...

	# ---------------- y[i] = sum_j B[i][j]*x[j] ----------------------
	movq	%rbx, %rsi		# walk over B row
	movq	%r15, %rdi		# walk over x
	movq	%r12, %rcx
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1

	movq	%rcx, %rax
	andq	$7, %rax
	jz	.Lb_vec
.Lb_scalar:
	vmovsd	(%rsi), %xmm2
	vmulsd	(%rdi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rax
	jnz	.Lb_scalar
.Lb_vec:
	shrq	$3, %rcx
	jz	.Lb_reduce
.Lb_vloop:
	vmovupd	0(%rsi),  %ymm2
	vmovupd	32(%rsi), %ymm3
	vmulpd	0(%rdi),  %ymm2, %ymm2
	vmulpd	32(%rdi), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %rsi
	addq	$64, %rdi
	decq	%rcx
	jnz	.Lb_vloop
.Lb_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# low double = sum_j B[i][j]*x[j]

	# ---------------- y[i] = alpha*tmp[i] + beta*sum_B ----------------
	vmulsd	%xmm13, %xmm0, %xmm2	# beta  * sum_B
	vmulsd	%xmm12, (%r11), %xmm3	# alpha * tmp[i]
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10)		# y[i] = ...

	# ---------------- move on to the next row ------------------------
	addq	%r13, %rbp		# next row of A
	addq	%r13, %rbx		# next row of B
	addq	$8, %r11		# next tmp[i]
	addq	$8, %r10		# next y[i]
	decq	%r14
	jnz	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv
