# syrk: C = beta*C + alpha*A*A^T for the lower triangle (j <= i), row-major.
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

	.text
	.globl syrk
	.type syrk, @function
syrk:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# callee-saved persistent state
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = m
	mov	%rdx, %rbx		# rbx = C base
	mov	%rcx, %rbp		# rbp = A base
	imul	$8, %rsi, %r14		# r14 = m*8 (byte row stride of A)
	mov	%rdi, %r15
	shl	$3, %r15		# r15 = n*8 (byte row stride of C)

	vmovapd	%xmm0, %xmm8		# xmm8 = alpha
	vmovapd	%xmm1, %xmm9		# xmm9 = beta

	xor	%edi, %edi		# i = 0
.Louter:
	# r11 = C + i*n*8   (start of C row i; element (i,j) at r11 + j*8)
	mov	%rdi, %rax
	imul	%r15, %rax
	add	%rbx, %rax
	mov	%rax, %r11

	# r8 = A + i*m*8 (base of A row i); reloaded into rdx for every j
	mov	%rdi, %rax
	imul	%r14, %rax
	add	%rbp, %rax
	mov	%rax, %r8

	mov	%rbp, %rcx		# rcx = A row 0; += r14 per j
	xor	%esi, %esi		# j = 0
.Lmiddle:
	mov	%r8, %rdx		# rdx = A row i running pointer (reset per j)

	# dot = sum_k A[i][k] * A[j][k]
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator pair 1
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator pair 2
	vxorpd	%xmm4, %xmm4, %xmm4	# scalar tail accumulator

	mov	%r13, %r10
	and	$-8, %r10		# r10 = m & ~7 (vector part covers 8-elem blocks)
	xor	%r9, %r9		# k = 0
.Lvec:
	cmp	%r10, %r9
	jae	.Ltail
	# block 1: k..k+3
	vbroadcastsd	(%rdx), %ymm6		# A[i][k] broadcast (AVX2 mem form)
	vmovupd		(%rcx), %ymm4		# A[j][k..k+3]
	vmul	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	# block 2: k+4..k+7
	vbroadcastsd	8(%rdx), %ymm7		# A[i][k+4]
	vmovupd		32(%rcx), %ymm5		# A[j][k+4..k+7]
	vmul	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	add	$64, %rdx
	add	$64, %rcx
	add	$8, %r9
	jmp	.Lvec

.Ltail:
	# scalar remainder: k = nv .. m-1 (0..7 iterations)
	cmp	%r13, %r9
	jae	.Lreduce
	vmovsd		(%rdx), %xmm5		# A[i][k]
	vmulsd		(%rcx), %xmm5, %xmm5	# * A[j][k]
	vaddsd	%xmm5, %xmm4, %xmm4
	add	$8, %rdx
	add	$8, %rcx
	inc	%r9
	jmp	.Ltail

.Lreduce:
	# horizontal sum of ymm2
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	# horizontal sum of ymm3
	vextractf128	$1, %ymm3, %xmm6
	vaddpd	%xmm6, %xmm3, %xmm3
	# pairwise then full horizontal add of each
	vhaddpd	%xmm2, %xmm2, %xmm2	# low 64 = sum of all 4 lanes
	vhaddpd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2	# add scalar tail
	vmulsd	%xmm8, %xmm2, %xmm2	# alpha * dot

	# C[i][j] = alpha*dot + beta*C[i][j]  (store only for j <= i)
	vmovsd		(%r11), %xmm5		# old C[i][j]
	vmulsd	%xmm9, %xmm5, %xmm5	# beta * C[i][j]
	vaddsd	%xmm2, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11)		# lower-triangle store only

	add	$8, %r11		# next C element
	add	%r14, %rcx		# next A row (j+1)
	inc	%rsi
	cmp	%rdi, %rsi
	jle	.Lmiddle		# j <= i keeps us in the lower triangle

	inc	%rdi
	cmp	%r12, %rdi
	jl	.Louter

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size syrk, .-syrk
