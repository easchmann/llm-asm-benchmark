	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# System V args:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Strategy:
#   1) y[0..n-1] = 0
#   2) for each row i: tmp[i] = dot(A[i,:], x), then y += tmp[i] * A[i,:]
# This computes y = A^T (A x) and fills tmp with A x.
#
# Register use inside main loop:
#   rdi = m (bound), rsi = n, rdx = i, rcx = x, r8  = y
#   r9  = tmp pointer (advanced), r10 = row pointer into A
#   r11 = n & ~7 (8-wide loop bound), rbx = n & ~3 (4-wide step bound)
#   rax = column index j

atax:
	push	%rbx

	mov	%rsi, %r11
	and	$-8, %r11		# n rounded down to multiple of 8
	mov	%rsi, %rbx
	and	$-4, %rbx		# n rounded down to multiple of 4

	# ---- zero y ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%eax, %eax
.Lzero8:
	cmp	%r11, %rax
	jae	.Lzero4
	vmovupd	%ymm0, (%r8,%rax,8)
	vmovupd	%ymm0, 32(%r8,%rax,8)
	add	$8, %rax
	jmp	.Lzero8
.Lzero4:
	cmp	%rbx, %rax
	jae	.Lzero1
	vmovupd	%ymm0, (%r8,%rax,8)
	add	$4, %rax
.Lzero1:
	cmp	%rsi, %rax
	jae	.LzeroDone
.Lzero1s:
	vmovsd	%xmm0, (%r8,%rax,8)
	inc	%rax
	cmp	%rsi, %rax
	jb	.Lzero1s
.LzeroDone:

	mov	%rdx, %r10		# r10 = &A[0]
	xor	%edx, %edx		# i = 0

.Lrow:
	# ---- tmp[i] = dot(row, x) ----
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 1
	xor	%eax, %eax		# j = 0
.Ldot8:
	cmp	%r11, %rax
	jae	.Ldot4
	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	32(%r10,%rax,8), %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vmovupd	32(%rcx,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$8, %rax
	jmp	.Ldot8
.Ldot4:
	cmp	%rbx, %rax
	jae	.Ldot1
	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax
.Ldot1:
	cmp	%rsi, %rax
	jae	.LdotH
.Ldot1s:
	vmovsd	(%r10,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	inc	%rax
	cmp	%rsi, %rax
	jb	.Ldot1s
.LdotH:
	# horizontal sum of ymm0+ymm1 into xmm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)		# tmp[i]

	# ---- y += tmp[i] * row ----
	vbroadcastsd (%r9), %ymm1
	xor	%eax, %eax		# j = 0
.Lsaxpy8:
	cmp	%r11, %rax
	jae	.Lsaxpy4
	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	32(%r10,%rax,8), %ymm3
	vmovupd	(%r8,%rax,8), %ymm4
	vmovupd	32(%r8,%rax,8), %ymm5
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm2, (%r8,%rax,8)
	vmovupd	%ymm3, 32(%r8,%rax,8)
	add	$8, %rax
	jmp	.Lsaxpy8
.Lsaxpy4:
	cmp	%rbx, %rax
	jae	.Lsaxpy1
	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax,8)
	add	$4, %rax
.Lsaxpy1:
	cmp	%rsi, %rax
	jae	.LrowNext
.Lsaxpy1s:
	vmovsd	(%r10,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%rax,8)
	inc	%rax
	cmp	%rsi, %rax
	jb	.Lsaxpy1s

.LrowNext:
	add	$8, %r9			# advance tmp pointer
	lea	(%r10,%rsi,8), %r10	# advance row pointer by n doubles
	inc	%rdx
	cmp	%rdi, %rdx
	jb	.Lrow

	vzeroupper
	pop	%rbx
	ret

	.size	atax, .-atax
	.section .note.GNU-stack,"",@progbits
