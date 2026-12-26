# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C: n x n row-major; A: n x m row-major.
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i.
# Entries of C above the diagonal (j > i) are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).
# Uses AVX (no AVX-512 required).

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
	sub	$56, %rsp			# keep stack 16-byte aligned

	# Save integer arguments
	mov	%rdi, %r10			# r10 = n
	mov	%rsi, %rbx			# rbx = m
	mov	%rdx, %r9			# r9  = C base
	mov	%rcx, %r8			# r8  = A base

	# Save FP arguments on the stack (xmm6/xmm7 are callee-saved)
	vmovapd	%xmm0, (%rsp)			# alpha
	vmovapd	%xmm1, 16(%rsp)			# beta

	# Byte strides
	mov	%rsi, %r11
	shl	$3, %r11			# r11 = 8*m (A row stride)
	shl	$3, %rdi			# rdi = 8*n (C row stride)

	# Row base pointers
	mov	%r8, %r12			# r12 = &A[i][0]   (starts i = 0)
	mov	%r9, %r13			# r13 = &C[i][0]   (starts i = 0)

	xor	%ebp, %ebp			# i = 0

.Lrow_loop:
	cmp	%r10, %rbp
	jae	.Ldone				# i >= n -> finished

	mov	%r8, %r14			# r14 = &A[j][0], j starts at 0
	mov	%r13, %r15			# r15 = &C[i][j], j starts at 0
	xor	%ecx, %ecx			# j = 0
	vmovsd	(%rsp), %xmm6			# xmm6 = alpha
	vmovsd	16(%rsp), %xmm7			# xmm7 = beta

.Lcol_loop:
	# ---- dot product: sum_k A[i][k]*A[j][k] ----
	vxorpd	%ymm0, %ymm0, %ymm0		# acc0 = 0
	vxorpd	%ymm1, %ymm1, %ymm1		# acc1 = 0

	xor	%eax, %eax			# k = 0
	mov	%rbx, %rdx
	and	$-16, %rdx			# rdx = m & ~15
	cmp	%rax, %rdx
	jbe	.Lk_rest			# m < 16 -> skip main loop

.Lk16:
	vmovupd	(%r12,%rax,8), %ymm2		# A[i][k .. k+3]
	vmovupd	(%r14,%rax,8), %ymm3		# A[j][k .. k+3]
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%r12,%rax,8), %ymm2		# k+4 .. k+7
	vmovupd	32(%r14,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	64(%r12,%rax,8), %ymm2		# k+8 .. k+11
	vmovupd	64(%r14,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	96(%r12,%rax,8), %ymm2		# k+12 .. k+15
	vmovupd	96(%r14,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	add	$16, %rax
	cmp	%rdx, %rax
	jb	.Lk16

.Lk_rest:
	mov	%rbx, %rdx
	and	$-4, %rdx			# rdx = m & ~3
	cmp	%rax, %rdx
	jbe	.Lk_tail

.Lk4:
	vmovupd	(%r12,%rax,8), %ymm2
	vmovupd	(%r14,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax
	cmp	%rdx, %rax
	jb	.Lk4

.Lk_tail:
	cmp	%rax, %rbx
	jbe	.Lk_hsum
	vmovsd	(%r12,%rax,8), %xmm2		# A[i][k]
	vmulsd	(%r14,%rax,8), %xmm2, %xmm2	# * A[j][k]
	vaddsd	%xmm2, %xmm0, %xmm0
	inc	%rax
	jmp	.Lk_tail

.Lk_hsum:
	# horizontal sum: ymm0 = [a0,a1,a2,a3], ymm1 = [b0,b1,b2,b3]
	vaddpd	%ymm1, %ymm0, %ymm2		# ymm2 = [t0,t1,t2,t3] with ti = ai+bi
	vextractf128 $1, %ymm2, %xmm3		# xmm3 = [t2, t3]
	vaddpd	%xmm3, %xmm2, %xmm2		# xmm2 = [t0+t2, t1+t3]
	vunpckhpd %xmm2, %xmm2, %xmm3		# xmm3 = [t1+t3, t1+t3]
	vaddsd	%xmm3, %xmm2, %xmm2		# xmm2 low = t0+t1+t2+t3 (full dot product)

	# ---- C[i][j] = beta*C[i][j] + alpha*dot ----
	vmulsd	%xmm6, %xmm2, %xmm2		# alpha * dot
	vmovsd	(%r15), %xmm4			# C[i][j]
	vmulsd	%xmm7, %xmm4, %xmm4		# beta * C[i][j]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15)			# store C[i][j]

	# ---- advance j ----
	add	$8, %r15			# next C element
	add	%r11, %r14			# next A row (8*m bytes)
	inc	%rcx				# j++
	cmp	%rbp, %rcx
	jbe	.Lcol_loop			# while (j <= i)

	# ---- advance i ----
	add	%r11, %r12			# &A[i+1][0]
	add	%rdi, %r13			# &C[i+1][0]
	inc	%rbp				# i++
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	add	$56, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	syrk, .-syrk
