	.text
	.globl	combo_matvec
	.type	combo_matvec, @function

# void combo_matvec(double *out, const double *Q, double b2, long n,
#                   double *work, const double *P, double a1, const double *xv)
#
# System V AMD64 calling convention:
#   rdi  = out
#   rsi  = Q      (n x n, column-major)
#   xmm0 = b2
#   rdx  = n
#   rcx  = work   (scratch; not needed by this implementation)
#   r8   = P      (n x n, column-major)
#   xmm1 = a1
#   r9   = xv
#
# Computes out = a1*P*xv + b2*Q*xv one matrix column at a time:
#     out += xv[j] * (a1*P(:,j) + b2*Q(:,j)),   j = 0 .. n-1
# Column-major storage makes each column a contiguous vector, processed
# 4 doubles at a time with AVX, with a scalar tail.

combo_matvec:
	vbroadcastsd	%xmm0, %ymm2		# ymm2 = b2 in all 4 lanes
	vbroadcastsd	%xmm1, %ymm3		# ymm3 = a1 in all 4 lanes

	mov	%rdx, %rcx
	shl	$3, %rcx			# rcx = 8*n = column stride (bytes)

	mov	%rdx, %rax
	and	$-4, %rax			# rax = n rounded down to mult. of 4

	# ---- out[0..n) = 0 (initial contents are undefined) ----
	vxorpd	%ymm4, %ymm4, %ymm4
	xor	%r11, %r11			# i = 0
.Lzero_vec:
	cmp	%rax, %r11
	jge	.Lzero_tail
	vmovupd	%ymm4, (%rdi,%r11,8)
	add	$4, %r11
	jmp	.Lzero_vec
.Lzero_tail:
	cmp	%rdx, %r11
	jge	.Lzero_done
	vmovsd	%xmm4, (%rdi,%r11,8)
	inc	%r11
	jmp	.Lzero_tail
.Lzero_done:

	# ---- loop over columns j ----
	xor	%r10, %r10			# j = 0
.Lcol:
	cmp	%rdx, %r10
	jge	.Ldone
	vbroadcastsd	(%r9), %ymm5		# ymm5 = xv[j] in all 4 lanes

	xor	%r11, %r11			# i = 0
.Lrow_vec:
	cmp	%rax, %r11
	jge	.Lrow_tail
	vmovupd	(%r8,%r11,8), %ymm0		# P(i..i+3, j)
	vmulpd	%ymm3, %ymm0, %ymm0		# a1 * P(:,j)
	vmovupd	(%rsi,%r11,8), %ymm1		# Q(i..i+3, j)
	vmulpd	%ymm2, %ymm1, %ymm1		# b2 * Q(:,j)
	vaddpd	%ymm1, %ymm0, %ymm0		# a1*P(:,j) + b2*Q(:,j)
	vmulpd	%ymm5, %ymm0, %ymm0		# * xv[j]
	vaddpd	(%rdi,%r11,8), %ymm0, %ymm0	# out += ...
	vmovupd	%ymm0, (%rdi,%r11,8)
	add	$4, %r11
	jmp	.Lrow_vec
.Lrow_tail:
	cmp	%rdx, %r11
	jge	.Lcol_done
	vmovsd	(%r8,%r11,8), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0		# a1 * P(i,j)
	vmovsd	(%rsi,%r11,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1		# b2 * Q(i,j)
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0		# * xv[j]
	vaddsd	(%rdi,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%r11,8)
	inc	%r11
	jmp	.Lrow_tail
.Lcol_done:
	add	%rcx, %r8			# advance P to next column
	add	%rcx, %rsi			# advance Q to next column
	add	$8, %r9				# advance xv to next element
	inc	%r10
	jmp	.Lcol

.Ldone:
	vzeroupper
	ret
	.size	combo_matvec, .-combo_matvec

	.section	.note.GNU-stack,"",@progbits
