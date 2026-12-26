	.file	"syrk.S"
	.text
	.globl	syrk
	.type	syrk, @function
	# void syrk(long n, long m, double alpha, double beta,
	#           double *C, const double *A)
	# SysV: n=rdi  m=rsi  C=rdx  A=rcx  alpha=xmm0  beta=xmm1
	# C: n x n, A: n x m, row-major; only j <= i updated.
syrk:
	pushq	%rbx			# callee-saved

	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = (m/4)*4, vector part length
	movq	%rdx, %r9		# r9 = pointer to current row of C
	movq	%rcx, %r8		# r8 = pointer to row i of A
	xorq	%rdx, %rdx		# i = 0 (rdx freed: C ptr moved to r9)

	# ---------------- outer loop over rows i ----------------
.Li_loop:
	cmpq	%rdi, %rdx
	jge	.Li_done

	movq	%rcx, %r10		# r10 = pointer to row j of A
	xorq	%r11, %r11		# j = 0

	# ---------------- inner loop over j <= i ----------------
.Lj_loop:
	cmpq	%rdx, %r11
	jg	.Lj_done		# leave entries with j > i alone

	# ---- dot product d = A[i] . A[j] (two contiguous rows) ----
	vpxor	%ymm2, %ymm2, %ymm2	# accumulator = 0
	xorq	%rax, %rax		# k = 0
	cmpq	$4, %rbx
	jl	.Lreduce		# no full vector: skip vector part

.Lk_vec:
	vmovupd	(%r8,%rax,8), %ymm3	# unaligned load of A[i][k..k+3]
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm2
	addq	$4, %rax
	cmpq	%rbx, %rax
	jl	.Lk_vec

	# horizontal reduction of the four lanes -> scalar in xmm2
.Lreduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# [a0+a2, a1+a3]
	vunpckhpd	%xmm2, %xmm2, %xmm3	# xmm3 low = a1+a3
	vaddsd	%xmm3, %xmm2, %xmm2	# full vector sum

	cmpq	%rsi, %rax
	jge	.Ldot			# scalar tail empty?

.Lk_scal:
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lk_scal

	# ---- C[i][j] = beta * C[i][j] + alpha * d ----
.Ldot:
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * d
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3	# beta * C[i][j]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10		# next row of A (j+1)
	incq	%r11
	jmp	.Lj_loop

	# ---------------- advance to next row ----------------
.Lj_done:
	leaq	(%r9,%rdi,8), %r9		# next row of C
	leaq	(%r8,%rsi,8), %r8		# next row of A (i+1)
	incq	%rdx
	jmp	.Li_loop

.Li_done:
	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
