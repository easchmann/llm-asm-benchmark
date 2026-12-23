# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T r and q = A p for an n x m row-major matrix A.
# Only AVX / AVX2 (no FMA3, no AVX-512). Unaligned accesses everywhere.

	.text
	.globl bicg
	.type  bicg, @function
bicg:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Six pushes: rsp = entry_rsp - 48. The 7th argument (r) sits at
	# entry_rsp + 8, i.e. 56(%rsp). Read it BEFORE touching anything.
	mov	56(%rsp), %rsi		# rsi = r (moving r pointer, advanced below)

	# Callee-saved register assignment:
	#   rbp = m
	#   rbx = s base pointer
	#   r12 = q running pointer
	#   r13 = A current row pointer
	#   r14 = outer loop counter (n)
	#   r15 = vectorized row length V = m & ~3
	mov	%rsi, %r14		# save n first (rsi is about to be reused)
	mov	56(%rsp), %rsi		# rsi = r pointer (keep it; advanced +8 per row)
	mov	%rdi, %rbp		# m
	mov	%rdx, %r13		# A
	mov	%rcx, %rbx		# s
	mov	%r8,  %r12		# q
	# r9 holds p (used directly, never modified)

	mov	%rbp, %r15
	and	$-4, %r15		# V = m & ~3

	# ------------------------------------------------------------------
	# Phase 1: zero-fill s[0..m-1]
	# ------------------------------------------------------------------
	test	%r15, %r15
	je	.Lzerotail
	mov	%rbx, %r10
	vxorps	%ymm3, %ymm3, %ymm3
	mov	%r15, %rcx
.Lzvec:
	vmovupd	%ymm3, (%r10)
	add	$32, %r10
	sub	$4, %rcx
	jne	.Lzvec
.Lzerotail:
	mov	%rbp, %rcx
	and	$3, %rcx		# T = m & 3
	je	.Lzerodone
	mov	%rbx, %r10
	vxorps	%xmm3, %xmm3, %xmm3
.Lztail:
	vmovsd	%xmm3, (%r10)
	add	$8, %r10
	dec	%rcx
	jne	.Lztail
.Lzerodone:

	# ------------------------------------------------------------------
	# Phase 2: outer loop over rows i = 0..n-1
	# ------------------------------------------------------------------
.Louter:
	mov	%r13, %rdi		# moving pointer into current A row
	mov	%r9,  %rax		# moving pointer into p
	mov	%rbx, %r10		# moving pointer into s
	vxorps	%ymm0, %ymm0, %ymm0	# dot-product accumulator for q[i]
	vbroadcastsd (%rsi), %ymm2	# broadcast r[i] for the whole row

	# Vector part: 4 columns per iteration
	mov	%r15, %rcx
	test	%rcx, %rcx
	je	.Lvecdone
.Lvec:
	vmovupd	(%rdi), %ymm3		# A[i*m+j .. +3]
	vmovupd	(%rax), %ymm4		# p[j .. +3]
	vmulpd	%ymm4, %ymm3, %ymm3	# A * p
	vaddpd	%ymm3, %ymm0, %ymm0	# accumulate dot product
	vmulpd	%ymm2, %ymm3, %ymm5	# A * r[i] (broadcast)
	vmovupd	(%r10), %ymm6		# current s block
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r10)		# s += A * r[i]
	add	$32, %rdi
	add	$32, %rax
	add	$32, %r10
	sub	$4, %rcx
	jne	.Lvec
.Lvecdone:

	# Scalar tail: remaining T = m & 3 columns
	mov	%rbp, %rcx
	and	$3, %rcx
	je	.Ltaildone
.Ltail:
	vmovsd	(%rdi), %xmm3
	vmulsd	(%rax), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm2, %xmm3, %xmm4
	vmovsd	(%r10), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r10)
	add	$8, %rdi
	add	$8, %rax
	add	$8, %r10
	dec	%rcx
	jne	.Ltail
.Ltaildone:

	# Per-row epilogue: horizontal reduction, store q[i], advance pointers
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lane0 += lane2, lane1 += lane3
	vhaddpd	%xmm0, %xmm0, %xmm0	# full dot product in low lane
	vmovsd	%xmm0, (%r12)
	add	$8, %r12
	lea	(%r13, %rbp, 8), %r13	# advance to next A row (8*m bytes)
	add	$8, %rsi		# next r element
	dec	%r14
	jne	.Louter

	# ------------------------------------------------------------------
	# Phase 3: epilogue
	# ------------------------------------------------------------------
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	bicg, .-bicg
