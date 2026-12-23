# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C: n x n row-major, A: n x m row-major.
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k],  for j <= i.
# Entries with j > i are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	# Save arguments in stable registers
	mov	%rdi, %r10			# r10 = n
	mov	%rsi, %rbx			# rbx = m
	mov	%rdx, %r9			# r9  = C base
	mov	%rcx, %r8			# r8  = A base

	# Broadcast alpha and beta (kept across the whole computation)
	vbroadcastsd	%xmm0, %ymm14		# ymm14 = alpha (all lanes)
	vbroadcastsd	%xmm1, %ymm15		# ymm15 = beta  (all lanes)

	# Byte strides: A row stride = 8*m, C row stride = 8*n
	shl	$3, %rsi			# rsi = 8*m
	shl	$3, %rdi			# rdi = 8*n

	mov	%r8, %r12			# r12 = &A[i][0]   (starts i = 0)
	mov	%r9, %r13			# r13 = &C[i][0]   (starts i = 0)
	xor	%ebp, %ebp			# i = 0

.Lrow_loop:
	cmp	%r10, %rbp
	jae	.Ldone				# i >= n -> finished

	mov	%r8, %r14			# r14 = &A[j][0], j starts at 0
	mov	%r13, %r15			# r15 = &C[i][j], j starts at 0
	xor	%ecx, %ecx			# j = 0

.Lcol_loop:
	# ---- dot product: xmm0 = sum_k A[i][k] * A[j][k] ----
	vxorpd	%ymm0, %ymm0, %ymm0		# acc0 = 0
	vmovapd	%ymm0, %ymm1			# acc1 = 0
	vmovapd	%ymm0, %ymm2			# acc2 = 0
	vmovapd	%ymm0, %ymm3			# acc3 = 0

	xor	%eax, %eax			# k = 0
	mov	%rbx, %rdx
	and	$-16, %rdx			# rdx = m & ~15
	cmp	%rdx, %rax
	jae	.Lvec4				# skip main loop if m < 16

.Lmain16:
	vmovupd	(%r12,%rax,8), %ymm4
	vmovupd	(%r14,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r12,%rax,8), %ymm4
	vmovupd	32(%r14,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%r12,%rax,8), %ymm4
	vmovupd	64(%r14,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%r12,%rax,8), %ymm4
	vmovupd	96(%r14,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	add	$16, %rax
	cmp	%rdx, %rax
	jb	.Lmain16

.Lvec4:
	mov	%rbx, %r11
	and	$-4, %r11			# r11 = m & ~3
.Lmain4:
	cmp	%r11, %rax
	jae	.Ltail
	vmovupd	(%r12,%rax,8), %ymm4
	vmovupd	(%r14,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	add	$4, %rax
	jmp	.Lmain4

.Ltail:
	cmp	%rbx, %rax			# scalar remainder (m % 4 items, <= 3)
	jae	.Lreduce
	vmovsd	(%r12,%rax,8), %xmm4
	vmulsd	(%r14,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	inc	%rax
	jmp	.Ltail

.Lreduce:
	# horizontal sum of the four accumulators
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1 = high lane
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = dot product

	# ---- C[i][j] = beta*C[i][j] + alpha*dot ----
	vmulsd	%xmm14, %xmm0, %xmm0		# alpha * dot
	vmovsd	(%r15), %xmm1			# C[i][j]
	vmulsd	%xmm15, %xmm1, %xmm1		# beta * C[i][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)

	# ---- advance j ----
	add	$8, %r15			# next C element
	add	%rsi, %r14			# next A row (8*m bytes)
	inc	%rcx				# j++
	cmp	%rbp, %rcx
	jbe	.Lcol_loop			# while (j <= i)

	# ---- advance i ----
	add	%rsi, %r12			# &A[i+1][0]
	add	%rdi, %r13			# &C[i+1][0]
	inc	%rbp				# i++
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	syrk, .-syrk
