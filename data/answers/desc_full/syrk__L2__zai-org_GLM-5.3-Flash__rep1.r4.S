# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C is n x n, A is n x m, both row-major: element (i,j) of a c-column matrix
# is at index i*c + j.  For every (i, j) with j <= i (lower triangle incl. diag):
#
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
#
# Entries with j > i are left untouched.  n, m >= 1 are runtime values.
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).  AVX only (no AVX-512).

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp			# rsp stays 16-byte aligned

	# Save floating-point arguments (only the low 64 bits matter)
	vmovsd	%xmm0, (%rsp)			# alpha
	vmovsd	%xmm1, 8(%rsp)			# beta

	# Integer arguments: n=rdi, m=rsi, C=rdx, A=rcx
	mov	%rdi, %r10			# r10 = n
	mov	%rsi, %rbx			# rbx = m
	shl	$3, %rsi
	mov	%rsi, %r11			# r11 = 8*m  : byte stride of A rows
	shl	$3, %rdi			# rdi = 8*n  : byte stride of C rows
	mov	%rcx, %r9			# r9  = A base (kept constant)
	mov	%rdx, %r13			# r13 = &C[i][0], i = 0
	mov	%r9, %r12			# r12 = &A[i][0], i = 0
	xor	%ebp, %ebp			# i = 0

.Lrow_loop:
	cmp	%r10, %rbp			# i >= n ?
	jae	.Ldone

	mov	%r9, %r14			# r14 = &A[j][0], j = 0
	mov	%r13, %r15			# r15 = &C[i][j], j = 0
	xor	%ecx, %ecx			# j = 0

.Lcol_loop:
	# ---- dot = sum_k A[i][k] * A[j][k] ----
	vxorpd	%ymm0, %ymm0, %ymm0		# 4-lane accumulator
	xor	%eax, %eax			# k = 0
	mov	%rbx, %r8
	and	$-4, %r8			# r8 = m & ~3 (end of full 4-blocks)

.Lk4:
	cmp	%rax, %r8			# r8 - k ; exit if r8 <= k
	jbe	.Lk_tail
	vmovupd	(%r12,%rax,8), %ymm1		# A[i][k .. k+3]
	vmovupd	(%r14,%rax,8), %ymm2		# A[j][k .. k+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %rax
	jmp	.Lk4

.Lk_tail:
	cmp	%rax, %rbx			# m <= k ? (rbx - rax)
	jbe	.Lhsum
	vmovsd	(%r12,%rax,8), %xmm1		# A[i][k]
	vmulsd	(%r14,%rax,8), %xmm1, %xmm1	# * A[j][k]
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rax
	jmp	.Lk_tail

.Lhsum:
	# Horizontal sum of the 4 lanes of ymm0.
	vextractf128 $1, %ymm0, %xmm1		# xmm1 = [s2, s3]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [s0+s2, s1+s3]
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1 = [s1+s3, s1+s3]
	vaddsd	%xmm1, %xmm0, %xmm0		# full dot product

	# ---- C[i][j] = alpha*dot + beta*C[i][j] ----
	vmulsd	(%rsp), %xmm0, %xmm0		# alpha * dot
	vmovsd	(%r15), %xmm2			# C[i][j]
	vmovsd	8(%rsp), %xmm3			# beta
	vmulsd	%xmm3, %xmm2, %xmm2		# beta * C[i][j]
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)			# store (only j <= i)

	# ---- advance j ----
	add	$8, %r15			# &C[i][j+1]
	add	%r11, %r14			# &A[j+1][0]  (8*m bytes)
	inc	%rcx				# j++
	cmp	%rbp, %rcx			# rcx - i ; loop while j <= i
	jbe	.Lcol_loop

	# ---- advance i ----
	add	%r11, %r12			# &A[i+1][0]
	add	%rdi, %r13			# &C[i+1][0]
	inc	%rbp				# i++
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	syrk, .-syrk

	.section .note.GNU-stack,"",@progbits
