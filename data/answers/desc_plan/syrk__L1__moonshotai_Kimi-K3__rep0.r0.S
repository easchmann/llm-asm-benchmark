	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64 argument registers:
#   n = rdi, m = rsi, C = rdx, A = rcx, alpha = xmm0, beta = xmm1
#
# C is n x n row-major, A is n x m row-major.
# Only C[i][j] with j <= i is updated:
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
#
# The reduction over k runs along contiguous memory, so it is done with
# 256-bit AVX vectors (4 doubles per step) plus a scalar tail.  FMA is not
# used (it is a separate ISA extension, not part of AVX/AVX2).

syrk:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = m
	mov	%rdx, %r14		# r14 = C base
	mov	%rcx, %r15		# r15 = A base
	lea	(,%rsi,8), %rbp		# rbp = 8*m = A row stride in bytes
	vmovapd	%xmm0, %xmm4		# xmm4 = alpha
	vmovapd	%xmm1, %xmm5		# xmm5 = beta
	mov	%rsi, %rdi
	shr	$2, %rdi		# rdi = m>>2  (full 4-double blocks per row)
	and	$3, %rsi		# rsi = m & 3 (scalar tail elements per row)

	xor	%ebx, %ebx		# rbx = i = 0
	mov	%r15, %r8		# r8  = &A[i][0]
	mov	%r14, %r10		# r10 = &C[i][0]
	.p2align 4
.Li_loop:
	xor	%r11d, %r11d		# r11 = j = 0
	mov	%r15, %r9		# r9  = &A[j][0]
	mov	%r10, %rdx		# rdx = &C[i][j]
.Lj_loop:
	# --- dot = sum_{k=0..m-1} A[i][k] * A[j][k] ---
	xor	%eax, %eax		# rax = 8*k (byte offset into the two A rows)
	vxorpd	%ymm0, %ymm0, %ymm0	# 4-lane accumulator
	mov	%rdi, %rcx		# vector trip count
	test	%rcx, %rcx
	je	.Lreduce
	.p2align 4
.Lk_vec:
	vmovupd	(%r8,%rax), %ymm1	# A[i][k..k+3] (unaligned: rows are 8*m apart)
	vmovupd	(%r9,%rax), %ymm2	# A[j][k..k+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$32, %rax
	dec	%rcx
	jne	.Lk_vec
.Lreduce:
	# horizontal sum of ymm0 into the low lane of xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes now a0+a2, a1+a3
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	# scalar tail: remaining m & 3 elements (rax already at the right offset)
	mov	%rsi, %rcx
	test	%rcx, %rcx
	je	.Lcombine
.Lk_tail:
	vmovsd	(%r8,%rax), %xmm1	# A[i][k]
	vmulsd	(%r9,%rax), %xmm1, %xmm1	# A[i][k] * A[j][k]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rax
	dec	%rcx
	jne	.Lk_tail
.Lcombine:
	# C[i][j] = beta*C[i][j] + alpha*dot
	vmulsd	%xmm4, %xmm0, %xmm0	# alpha*dot
	vmovsd	(%rdx), %xmm3
	vmulsd	%xmm5, %xmm3, %xmm3	# beta*C[i][j]
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)		# only store in the function; j <= i here,
					# so the strict upper triangle is untouched
	# --- advance j ---
	add	$8, %rdx		# &C[i][j] -> next column
	add	%rbp, %r9		# &A[j][0] -> next A row
	inc	%r11
	cmp	%rbx, %r11		# while (j <= i)
	jle	.Lj_loop
	# --- advance i ---
	inc	%rbx
	add	%rbp, %r8		# &A[i][0] -> next A row
	lea	(,%r12,8), %rax		# 8*n = C row stride in bytes
	add	%rax, %r10		# &C[i][0] -> next C row
	cmp	%r12, %rbx		# while (i < n)
	jl	.Li_loop

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	syrk, .-syrk
