	.equ	L_NX,     -48
	.equ	L_NY,     -56
	.equ	L_B,      -64
	.equ	L_X,      -72
	.equ	L_ITERS,  -80
	.equ	L_R,      -88
	.equ	L_AP,     -96
	.equ	L_RR,     -104
	.equ	L_NEWRR,  -112
	.equ	L_ALPHA,  -120

# Subtract a contiguous source vector from a contiguous destination vector.
# Input: rax = destination, rdx = source, rcx = element count.
# Clobbers: rax, rdx, rcx, xmm0, xmm1, ymm0, ymm1.
	.macro	SUBV
	testq	%rcx, %rcx
	jz	.Lsub_done\@
.Lsub_vector\@:
	cmpq	$4, %rcx
	jb	.Lsub_tail\@
	vmovupd	(%rax), %ymm0
	vmovupd	(%rdx), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lsub_vector\@
.Lsub_tail\@:
	testq	%rcx, %rcx
	jz	.Lsub_done\@
.Lsub_scalar\@:
	vmovsd	(%rax), %xmm0
	vmovsd	(%rdx), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lsub_scalar\@
.Lsub_done\@:
	.endm

# Apply the seven-point operator.
# Input: rdi = source, rsi = destination.
# Persistent inputs:
#   r12 = N, r13 = ny*nz, r14 = nz, r15 = nx*ny.
# All work-array output is first overwritten with 6*source.
	.macro	APPLY
	movq	%rdi, %r10
	movq	%rsi, %r11

	movq	%r10, %rax
	movq	%r11, %rdx
	movq	%r12, %rcx
	vbroadcastsd	.LCsix(%rip), %ymm2
.Lapply_diag_vector\@:
	cmpq	$4, %rcx
	jb	.Lapply_diag_tail\@
	vmovupd	(%rax), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lapply_diag_vector\@
.Lapply_diag_tail\@:
	testq	%rcx, %rcx
	jz	.Lapply_i_setup\@
.Lapply_diag_scalar\@:
	vmovsd	(%rax), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lapply_diag_scalar\@

# Neighbors in the i direction.  Each direction is one contiguous range.
.Lapply_i_setup\@:
	cmpq	$1, L_NX(%rbp)
	je	.Lapply_j_setup\@

	movq	%r12, %rcx
	subq	%r13, %rcx
	leaq	(%r11,%r13,8), %rax
	movq	%r10, %rdx
	SUBV

	movq	%r12, %rcx
	subq	%r13, %rcx
	movq	%r11, %rax
	leaq	(%r10,%r13,8), %rdx
	SUBV

# Neighbors in the j direction, one i-plane at a time.
.Lapply_j_setup\@:
	cmpq	$1, L_NY(%rbp)
	je	.Lapply_k_setup\@

	movq	L_NX(%rbp), %r9
	movq	%r10, %rdi
	movq	%r11, %rsi
	movq	%r13, %r8
	subq	%r14, %r8
.Lapply_j_loop\@:
	leaq	(%rsi,%r14,8), %rax
	movq	%rdi, %rdx
	movq	%r8, %rcx
	SUBV

	movq	%rsi, %rax
	leaq	(%rdi,%r14,8), %rdx
	movq	%r8, %rcx
	SUBV

	leaq	(%rdi,%r13,8), %rdi
	leaq	(%rsi,%r13,8), %rsi
	decq	%r9
	jne	.Lapply_j_loop\@

# Neighbors in the k direction, one contiguous grid line at a time.
.Lapply_k_setup\@:
	cmpq	$1, %r14
	je	.Lapply_done\@

	movq	%r15, %r9
	movq	%r10, %rdi
	movq	%r11, %rsi
	movq	%r14, %r8
	decq	%r8
.Lapply_k_loop\@:
	leaq	8(%rsi), %rax
	movq	%rdi, %rdx
	movq	%r8, %rcx
	SUBV

	movq	%rsi, %rax
	leaq	8(%rdi), %rdx
	movq	%r8, %rcx
	SUBV

	leaq	(%rdi,%r14,8), %rdi
	leaq	(%rsi,%r14,8), %rsi
	decq	%r9
	jne	.Lapply_k_loop\@
.Lapply_done\@:
	.endm

# Dot product.
# Input: r8 and r9 = input pointers, rcx = element count.
# Output: xmm0 = dot product.
# Clobbers: r8, r9, rcx, xmm0-xmm3, ymm0-ymm3.
	.macro	DOT_PRODUCT
	vxorpd	%ymm3, %ymm3, %ymm3
.Ldot_vector\@:
	cmpq	$4, %rcx
	jb	.Ldot_reduce\@
	vmovupd	(%r8), %ymm0
	vmovupd	(%r9), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rcx
	jmp	.Ldot_vector\@
.Ldot_reduce\@:
	vextractf128	$1, %ymm3, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
.Ldot_tail\@:
	testq	%rcx, %rcx
	jz	.Ldot_done\@
	vmovsd	(%r8), %xmm0
	vmovsd	(%r9), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jmp	.Ldot_tail\@
.Ldot_done\@:
	vmovapd	%xmm3, %xmm0
	.endm

	.text
	.p2align	4
	.globl	cg
	.type	cg, @function
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	movq	%rdi, L_NX(%rbp)
	movq	%rsi, L_NY(%rbp)
	movq	%r14, %rax                 # harmless before r14 is initialized
	movq	%rdx, %r14                 # r14 = nz
	movq	%rcx, L_ITERS(%rbp)
	movq	%r8, L_B(%rbp)
	movq	%r9, L_X(%rbp)

	# r13 = plane size = ny*nz.
	movq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, %r13

	# r15 = nx*ny, r12 = N = nx*ny*nz.
	movq	%rdi, %r15
	imulq	%rsi, %r15
	movq	%r15, %r12
	imulq	%rdx, %r12

	# work contains p, r, and Ap, in that order.
	movq	16(%rbp), %rbx
	leaq	(%rbx,%r12,8), %rax
	movq	%rax, L_R(%rbp)
	leaq	(%rax,%r12,8), %rax
	movq	%rax, L_AP(%rbp)

	# Ap = A*x.
	movq	L_X(%rbp), %rdi
	movq	L_AP(%rbp), %rsi
	APPLY

	# r = p = b - Ap, while forming rr = r.r.
	movq	L_B(%rbp), %r8
	movq	L_AP(%rbp), %r9
	movq	L_R(%rbp), %r10
	movq	%rbx, %r11
	movq	%r12, %rcx
	vxorpd	%ymm3, %ymm3, %ymm3
.Linitial_vector:
	cmpq	$4, %rcx
	jb	.Linitial_reduce
	vmovupd	(%r8), %ymm0
	vmovupd	(%r9), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm0, (%r11)
	vmulpd	%ymm0, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rcx
	jmp	.Linitial_vector
.Linitial_reduce:
	vextractf128	$1, %ymm3, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
.Linitial_tail:
	testq	%rcx, %rcx
	jz	.Linitial_done
	vmovsd	(%r8), %xmm0
	vmovsd	(%r9), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	vmovsd	%xmm0, (%r11)
	vmulsd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	decq	%rcx
	jmp	.Linitial_tail
.Linitial_done:
	vmovsd	%xmm3, L_RR(%rbp)

	cmpq	$0, L_ITERS(%rbp)
	je	.Lreturn

.Literation:
	# Ap = A*p.
	movq	%rbx, %rdi
	movq	L_AP(%rbp), %rsi
	APPLY

	# alpha = rr / (p.Ap).
	movq	%rbx, %r8
	movq	L_AP(%rbp), %r9
	movq	%r12, %rcx
	DOT_PRODUCT
	vmovsd	L_RR(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, L_ALPHA(%rbp)
	vbroadcastsd	L_ALPHA(%rbp), %ymm2

	# x += alpha*p, r -= alpha*Ap, and form the new r.r.
	movq	L_X(%rbp), %r8
	movq	%rbx, %r9
	movq	L_AP(%rbp), %r10
	movq	L_R(%rbp), %r11
	movq	%r12, %rcx
	vxorpd	%ymm3, %ymm3, %ymm3
.Lupdate_vector:
	cmpq	$4, %rcx
	jb	.Lupdate_reduce
	vmovupd	(%r9), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%r8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)

	vmovupd	(%r10), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%r11), %ymm0
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)
	vmulpd	%ymm0, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rcx
	jmp	.Lupdate_vector
.Lupdate_reduce:
	vextractf128	$1, %ymm3, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
.Lupdate_tail:
	testq	%rcx, %rcx
	jz	.Lupdate_done
	vmovsd	(%r9), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	vmovsd	(%r10), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%r11), %xmm0
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	vmulsd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	decq	%rcx
	jmp	.Lupdate_tail
.Lupdate_done:
	vmovsd	%xmm3, L_NEWRR(%rbp)

	# beta = new_rr / old_rr; p = r + beta*p.
	vmovsd	L_RR(%rbp), %xmm0
	vmovsd	L_NEWRR(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, L_ALPHA(%rbp)
	vbroadcastsd	L_ALPHA(%rbp), %ymm2

	movq	%rbx, %r8
	movq	L_R(%rbp), %r9
	movq	%r12, %rcx
.Ldirection_vector:
	cmpq	$4, %rcx
	jb	.Ldirection_tail
	vmovupd	(%r8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%r9), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rcx
	jmp	.Ldirection_vector
.Ldirection_tail:
	testq	%rcx, %rcx
	jz	.Ldirection_done
.Ldirection_scalar:
	vmovsd	(%r8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r9), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jne	.Ldirection_scalar
.Ldirection_done:
	vmovsd	L_NEWRR(%rbp), %xmm0
	vmovsd	%xmm0, L_RR(%rbp)

	decq	L_ITERS(%rbp)
	jne	.Literation

.Lreturn:
	vmovsd	L_RR(%rbp), %xmm0
	vzeroupper
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cg, .-cg

	.section	.rodata
	.p2align	3
.LCsix:
	.double	6.0

	.section	.note.GNU-stack,"",@progbits
