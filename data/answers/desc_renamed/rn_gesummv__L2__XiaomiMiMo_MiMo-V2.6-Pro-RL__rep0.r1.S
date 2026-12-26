	.text
	.globl	combo_matvec
	.type	combo_matvec, @function
	.p2align	5

# void combo_matvec(double *out, const double *Q, double b2, long n,
#                   double *work, const double *P, double a1, const double *xv)
#
# System V arguments:
#   rdi = out   rsi = Q   xmm0 = b2   rdx = n
#   rcx = work  r8 = P    xmm1 = a1   r9  = xv
#
# Computes  out = a1 * (P * xv) + b2 * (Q * xv)
#   1) work = P * xv        (column-major saxpy, work zeroed first)
#   2) out  = Q * xv        (column-major saxpy, out zeroed first because
#                            its incoming contents are undefined)
#   3) out  = a1 * work + b2 * out

combo_matvec:
	pushq	%rbx
	pushq	%r12
	pushq	%r14
	subq	$16, %rsp
	movq	%rdx, %rbx			# rbx = n
	vmovsd	%xmm0, (%rsp)			# save b2 for the final combine
	vmovsd	%xmm1, 8(%rsp)			# save a1 for the final combine

	vpxor	%ymm0, %ymm0, %ymm0		# zero register

	# ---- zero work[0..n-1] and out[0..n-1] ----
	movq	%rcx, %rax			# rax = work element pointer
	movq	%rdi, %rdx			# rdx = out element pointer
	movq	%rbx, %r11			# r11 = elements left
.Lz_vec:
	cmpq	$4, %r11
	jb	.Lz_vec_end
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %r11
	jmp	.Lz_vec
.Lz_vec_end:
	testq	%r11, %r11
	jz	.Lz_done
.Lz_scal:
	vmovsd	%xmm0, (%rax)
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rax
	addq	$8, %rdx
	decq	%r11
	jnz	.Lz_scal
.Lz_done:

	# ---- pass 1 : work = P * xv (accumulate over columns of P) ----
	movq	%r8, %rax			# rax = current column of P
	movq	%r9, %r10			# r10 = current entry of xv
	movq	%rbx, %r11			# r11 = columns left
.LP_col:
	vbroadcastsd	(%r10), %ymm1		# ymm1 = xv[j] in all lanes
	movq	%rax, %rdx			# rdx = column element pointer
	movq	%rcx, %r12			# r12 = work element pointer
	movq	%rbx, %r14			# r14 = rows left
.LP_vec:
	cmpq	$4, %r14
	jb	.LP_vec_end
	vmovupd	(%rdx), %ymm2
	vmovupd	(%r12), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r12)
	addq	$32, %rdx
	addq	$32, %r12
	subq	$4, %r14
	jmp	.LP_vec
.LP_vec_end:
	cmpq	$2, %r14
	jb	.LP_scal_in
.LP_x2:
	vmovupd	(%rdx), %xmm2
	vmovupd	(%r12), %xmm3
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	%xmm3, %xmm2, %xmm2
	vmovupd	%xmm2, (%r12)
	addq	$16, %rdx
	addq	$16, %r12
	subq	$2, %r14
	cmpq	$2, %r14
	jae	.LP_x2
.LP_scal_in:
	testq	%r14, %r14
	jz	.LP_next
.LP_x1:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%r12), %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r12)
	addq	$8, %rdx
	addq	$8, %r12
	decq	%r14
	jnz	.LP_x1
.LP_next:
	leaq	(%rax,%rbx,8), %rax		# next column of P
	addq	$8, %r10			# next entry of xv
	decq	%r11
	jnz	.LP_col

	# ---- pass 2 : out = Q * xv (out was zeroed above) ----
	movq	%rsi, %rax			# rax = current column of Q
	movq	%r9, %r10			# r10 = current entry of xv
	movq	%rbx, %r11			# r11 = columns left
.LQ_col:
	vbroadcastsd	(%r10), %ymm1		# ymm1 = xv[j] in all lanes
	movq	%rax, %rdx			# rdx = column element pointer
	movq	%rdi, %r12			# r12 = out element pointer
	movq	%rbx, %r14			# r14 = rows left
.LQ_vec:
	cmpq	$4, %r14
	jb	.LQ_vec_end
	vmovupd	(%rdx), %ymm2
	vmovupd	(%r12), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r12)
	addq	$32, %rdx
	addq	$32, %r12
	subq	$4, %r14
	jmp	.LQ_vec
.LQ_vec_end:
	cmpq	$2, %r14
	jb	.LQ_scal_in
.LQ_x2:
	vmovupd	(%rdx), %xmm2
	vmovupd	(%r12), %xmm3
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	%xmm3, %xmm2, %xmm2
	vmovupd	%xmm2, (%r12)
	addq	$16, %rdx
	addq	$16, %r12
	subq	$2, %r14
	cmpq	$2, %r14
	jae	.LQ_x2
.LQ_scal_in:
	testq	%r14, %r14
	jz	.LQ_next
.LQ_x1:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%r12), %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r12)
	addq	$8, %rdx
	addq	$8, %r12
	decq	%r14
	jnz	.LQ_x1
.LQ_next:
	leaq	(%rax,%rbx,8), %rax		# next column of Q
	addq	$8, %r10			# next entry of xv
	decq	%r11
	jnz	.LQ_col

	# ---- pass 3 : out = a1 * work + b2 * out ----
	vbroadcastsd	8(%rsp), %ymm8		# a1 in all lanes
	vbroadcastsd	(%rsp), %ymm9		# b2 in all lanes
	movq	%rdi, %rax			# rax = out element pointer
	movq	%rcx, %r12			# r12 = work element pointer
	movq	%rbx, %r14			# r14 = elements left
.LC_vec:
	cmpq	$4, %r14
	jb	.LC_vec_end
	vmovupd	(%r12), %ymm0			# work = P*xv
	vmovupd	(%rax), %ymm1			# out  = Q*xv
	vmulpd	%ymm8, %ymm0, %ymm0		# a1 * (P*xv)
	vmulpd	%ymm9, %ymm1, %ymm1		# b2 * (Q*xv)
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$32, %r12
	subq	$4, %r14
	jmp	.LC_vec
.LC_vec_end:
	cmpq	$2, %r14
	jb	.LC_scal_in
.LC_x2:
	vmovupd	(%r12), %xmm0
	vmovupd	(%rax), %xmm1
	vmulpd	%xmm8, %xmm0, %xmm0
	vmulpd	%xmm9, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%rax)
	addq	$16, %rax
	addq	$16, %r12
	subq	$2, %r14
	cmpq	$2, %r14
	jae	.LC_x2
.LC_scal_in:
	testq	%r14, %r14
	jz	.LC_done
.LC_x1:
	vmovsd	(%r12), %xmm0
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm8, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %r12
	decq	%r14
	jnz	.LC_x1
.LC_done:
	vzeroupper				# leave the AVX state clean
	addq	$16, %rsp
	popq	%r14
	popq	%r12
	popq	%rbx
	ret
	.size	combo_matvec, .-combo_matvec

	.section	.note.GNU-stack,"",@progbits
