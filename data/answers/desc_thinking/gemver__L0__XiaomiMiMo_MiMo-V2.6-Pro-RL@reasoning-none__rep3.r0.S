# gemver kernel: x86-64 System V, GNU as, AT&T syntax
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# Arg map on entry:
#   n      %rdi
#   alpha  %xmm0
#   beta   %xmm1
#   A      %rsi
#   u1     %rdx
#   v1     %rcx
#   u2     %r8
#   v2     %r9
#   w      8(%rsp)
#   x      16(%rsp)
#   y      24(%rsp)
#   z      32(%rsp)

	.text
	.globl	gemver
	.p2align	4, 0x90
	.type	gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# Save alpha/beta to stack (callee-saved slots we control).
	movsd	%xmm0, -8(%rbp)		# alpha
	movsd	%xmm1, -16(%rbp)	# beta

	# ---- stack args: after 5 pushes + 8 (rbp) = 48 bytes ----
	# w  = 56(%rsp)? Let's compute: rbp = old rsp - 8.
	# Original stack args at 8(%rsp_in), 16, 24, 32.
	# rsp_in = rbp + 8 + 8*0 (rbp), i.e., rsp_in = rbp + 8 after push rbp?
	# Actually push rbp: rsp = rsp_in - 8. Then movq rsp,rbp -> rbp = rsp_in - 8.
	# After 5 pushes total rsp = rsp_in - 8 - 8*5 = rsp_in - 48.
	# We want rsp_in + 8 (w).  rsp_in = rbp+8. So w is at (rbp+8+8)=rbp+16.
	# Wait: original arg0 (if any) is at rsp_in+0. First stack arg is rsp_in+0.
	# For our function with 8 registers used (6 int + xmm), the 8th arg is first stack arg.
	# Args: n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z
	# Register: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# Stack (in order): w  = 0(%rsp_in), x = 8(%rsp_in), y = 16(%rsp_in), z = 24(%rsp_in)
	# rsp_in = rbp+8 -> w at rbp+8, x at rbp+16, y at rbp+24, z at rbp+32.

	movq	8(%rbp), %r12		# w
	movq	16(%rbp), %r13		# x
	movq	24(%rbp), %r14		# y
	movq	32(%rbp), %r15		# z

	# Nonvolatile registers we will use as scratch (must preserve):
	#   %rbx  = v1 base
	#   %r12  = w
	#   %r13  = x
	#   %r14  = y
	#   %r15  = z
	# We need additional registers for loop counters. Use caller-saved %rax,
	# %r10, %r11, and also push/pop %rbp-relative? Actually we can use %rdi as
	# n throughout; we only read it.
	#
	# Layout:
	#   n   = %rdi           (read-only)
	#   A   = %rsi           (read-only base)
	#   u1  = %rdx           (read-only)
	#   v1  = %rcx           (read-only)  -- copy to %rbx if needed
	#   u2  = %r8            (read-only)
	#   v2  = %r9            (read-only)
	#   w   = %r12
	#   x   = %r13
	#   y   = %r14
	#   z   = %r15

	# =========================================================================
	# PART 1:  A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	# =========================================================================

	xorq	%r10, %r10			# i = 0

.Lp1_i:
	cmpq	%rdi, %r10
	jae	.Lp1_done

	movsd	(%rdx,%r10,8), %xmm8		# u1[i]
	movsd	(%r8, %r10,8), %xmm9		# u2[i]

	# row pointer = A + i*n*8
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11		# r11 = &A[i*n]

	xorq	%rbx, %rbx			# j = 0

.Lp1_j:
	movq	%rdi, %rax
	subq	%rbx, %rax
	jz	.Lp1_row_end

	cmpq	$4, %rax
	jb	.Lp1_tail

	# Vector body (4 at a time)
	vbroadcastsd	%xmm8, %ymm2
	vbroadcastsd	%xmm9, %ymm3
	vmovupd	(%rcx,%rbx,8), %ymm4		# v1[j..j+3]
	vmovupd	(%r9, %rbx,8), %ymm5		# v2[j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm6
	vmulpd	%ymm3, %ymm5, %ymm7
	vaddpd	%ymm6, %ymm7, %ymm6
	vaddpd	(%r11,%rbx,8), %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rbx,8)

	addq	$4, %rbx

	# continue while remaining >= 4
	movq	%rdi, %rax
	subq	%rbx, %rax
	cmpq	$4, %rax
	jae	.Lp1_j

	testq	%rax, %rax
	jz	.Lp1_row_end
	jmp	.Lp1_tail

.Lp1_tail:
	movsd	(%rcx,%rbx,8), %xmm2
	movsd	(%r9, %rbx,8), %xmm3
	mulsd	%xmm8, %xmm2
	mulsd	%xmm9, %xmm3
	addsd	%xmm3, %xmm2
	addsd	(%r11,%rbx,8), %xmm2
	movsd	%xmm2, (%r11,%rbx,8)

	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lp1_tail

.Lp1_row_end:
	incq	%r10
	jmp	.Lp1_i

.Lp1_done:
	vzeroupper

	# =========================================================================
	# PART 2:  x[i] += beta * sum_j A[j*n + i] * y[j]
	# =========================================================================

	movsd	-16(%rbp), %xmm7		# beta
	xorq	%r10, %r10			# i = 0
.Lp2_i:
	cmpq	%rdi, %r10
	jae	.Lp2_done

	xorpd	%xmm0, %xmm0			# acc = 0
	xorq	%r11, %r11			# j = 0

.Lp2_j:
	cmpq	%rdi, %r11
	jae	.Lp2_acc

	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r10, %rax			# rax = j*n + i

	movsd	(%rsi,%rax,8), %xmm1
	mulsd	(%r14,%r11,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.Lp2_j

.Lp2_acc:
	mulsd	%xmm7, %xmm0
	addsd	(%r13,%r10,8), %xmm0
	movsd	%xmm0, (%r13,%r10,8)

	incq	%r10
	jmp	.Lp2_i

.Lp2_done:

	# =========================================================================
	# PART 3:  x[i] += z[i]
	# =========================================================================

	xorq	%r10, %r10
.Lp3:
	cmpq	%rdi, %r10
	jae	.Lp3_done

	movsd	(%r13,%r10,8), %xmm0
	addsd	(%r15,%r10,8), %xmm0
	movsd	%xmm0, (%r13,%r10,8)

	incq	%r10
	jmp	.Lp3

.Lp3_done:

	# =========================================================================
	# PART 4:  w[i] += alpha * sum_j A[i*n + j] * x[j]
	# =========================================================================

	movsd	-8(%rbp), %xmm7			# alpha
	xorq	%r10, %r10			# i = 0

.Lp4_i:
	cmpq	%rdi, %r10
	jae	.Lp4_done

	# row pointer = A + i*n*8
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11		# r11 = &A[i*n]

	xorpd	%xmm0, %xmm0			# acc = 0
	xorq	%rbx, %rbx			# j = 0

.Lp4_j:
	movq	%rdi, %rax
	subq	%rbx, %rax
	jz	.Lp4_acc

	cmpq	$4, %rax
	jb	.Lp4_tail

	# Vector accumulator
	vmovupd	(%r11,%rbx,8), %ymm2
	vmovupd	(%r13,%rbx,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vhaddpd	%ymm4, %ymm4, %ymm5
	vextractf128	$1, %ymm5, %xmm6
	addpd	%xmm6, %xmm5
	addsd	%xmm5, %xmm0
	vextractf128	$1, %ymm5, %xmm6
	addsd	%xmm6, %xmm0		# redundant but safe

	addq	$4, %rbx

	movq	%rdi, %rax
	subq	%rbx, %rax
	cmpq	$4, %rax
	jae	.Lp4_j

	testq	%rax, %rax
	jz	.Lp4_acc
	jmp	.Lp4_tail

.Lp4_tail:
	movsd	(%r11,%rbx,8), %xmm1
	mulsd	(%r13,%rbx,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lp4_tail

.Lp4_acc:
	mulsd	%xmm7, %xmm0
	addsd	(%r12,%r10,8), %xmm0
	movsd	%xmm0, (%r12,%r10,8)

	incq	%r10
	jmp	.Lp4_i

.Lp4_done:
	vzeroupper

	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack, "", @progbits
