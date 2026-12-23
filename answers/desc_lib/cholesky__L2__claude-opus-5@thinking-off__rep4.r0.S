	.text
	.globl	cholesky
	.type	cholesky, @function

#  long cholesky(long n, double *A)
#    rdi = n, rsi = A
#
#  Cholesky-Banachiewicz, row by row:
#    for i in 0..n-1:
#      for j in 0..i:
#        s = A[i][j] - sum_{k<j} L[i][k]*L[j][k]
#        j < i : L[i][j] = s / L[j][j]
#        j = i : s <= 0 (or NaN) -> return i+1 ; else L[i][i] = sqrt(s)
#    return 0
#
#  The dot product runs over contiguous elements of row i and row j,
#  so it is vectorized with AVX (two 4-wide accumulators).

cholesky:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	test	%rdi, %rdi
	jle	.Lok			# n <= 0: nothing to do

	mov	%rdi, %r14		# n
	lea	0(,%rdi,8), %r9		# row stride in bytes = 8*n

	xor	%r10, %r10		# i = 0
	mov	%rsi, %r11		# rowi = A + i*stride

.Lrow_loop:
	xor	%r12, %r12		# j = 0
	mov	%rsi, %r13		# rowj = A + j*stride

.Lcol_loop:
	# ---- s = rowi[j] - dot(rowi[0..j-1], rowj[0..j-1]) ----
	vxorpd	%xmm0, %xmm0, %xmm0	# scalar tail accumulator
	vxorpd	%xmm1, %xmm1, %xmm1	# vector accumulator 0 (ymm1)
	vxorpd	%xmm2, %xmm2, %xmm2	# vector accumulator 1 (ymm2)
	xor	%rax, %rax		# k = 0
	mov	%r12, %rcx		# count = j

	sub	$8, %rcx
	jb	.Ltail4

.Lloop8:
	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	32(%r11,%rax,8), %ymm5
	vmovupd	32(%r13,%rax,8), %ymm6
	vmulpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm2, %ymm2
	add	$8, %rax
	sub	$8, %rcx
	jae	.Lloop8

.Ltail4:
	add	$8, %rcx		# rcx = remaining count (0..7)
	cmp	$4, %rcx
	jb	.Ltail1
	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$4, %rax
	sub	$4, %rcx

.Ltail1:
	test	%rcx, %rcx
	jz	.Lreduce
.Lloop1:
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%r13,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	add	$1, %rax
	dec	%rcx
	jnz	.Lloop1

.Lreduce:
	vaddpd		%ymm2, %ymm1, %ymm1
	vextractf128	$1, %ymm1, %xmm4
	vaddpd		%xmm4, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm4
	vaddsd		%xmm4, %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0	# total dot product

	vmovsd	(%r11,%r12,8), %xmm1	# A[i][j]
	vsubsd	%xmm0, %xmm1, %xmm0	# s

	cmp	%r12, %r10
	je	.Ldiag

	# ---- off-diagonal: L[i][j] = s / L[j][j] ----
	vdivsd	(%r13,%r12,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r12,8)

	inc	%r12
	add	%r9, %r13
	jmp	.Lcol_loop

.Ldiag:
	# ---- diagonal: require s > 0 ----
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0		# compare s with 0.0
	jbe	.Lfail			# s <= 0 or NaN (unordered: CF=ZF=1)

	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r12,8)

	inc	%r10
	add	%r9, %r11
	cmp	%r14, %r10
	jl	.Lrow_loop

.Lok:
	xor	%eax, %eax
	jmp	.Ldone

.Lfail:
	lea	1(%r10), %rax		# return i+1

.Ldone:
	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
