# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Phase 1: E = A (ni x nk) * B (nk x nj)
# Phase 2: F = C (nj x nm) * D (nm x nl)
# Phase 3: G = E (ni x nj) * F (nj x nl)

	.text
	.globl	mm3
	.type	mm3, @function
	.p2align 4

# ------------------------------------------------------------------
# Kernel macro: one GEMM phase, textually expanded (no calls).
#   dstp : stack displacement of the destination matrix pointer
#   lhsp : stack displacement of the LHS matrix pointer
#   rhsp : stack displacement of the RHS matrix pointer
#   mreg : register holding the row count of the output
#   nreg : register holding the column count of the output
#   preg : register holding the contraction depth
#
# Uses:
#   rdx  = nbytes = n*8 (dst row stride == RHS row stride)
#   rbp  = p * nbytes   (used to unwind the k loop's rcx advance)
#   rsi,rdi,r8,r9 = row pointers X0..X3 of LHS (single-row path: rsi only)
#   r10  = d0, current destination row-block base
#   r11  = jbo, current column byte offset
#   rax  = k counter / temp
#   rcx  = running pointer to RHS row at current column offset
#   ymm0..ymm3 accumulators, ymm4 RHS block, ymm5 broadcast/product
# ------------------------------------------------------------------
.macro GEMM dstp, lhsp, rhsp, mreg, nreg, preg

	movq	\nreg, %rdx
	shlq	$3, %rdx			# rdx = nbytes = n*8
	movq	\preg, %rbp
	imulq	%rdx, %rbp			# rbp = p*nbytes
	movq	\mreg, %rax
	movq	%rax, (%rsp)			# rowsLeft = m

	movq	\lhsp(%rsp), %rsi		# X0 = LHS + 0
	movq	\preg, %rax
	shlq	$3, %rax			# p*8 = LHS row stride
	movq	%rsi, %rdi
	addq	%rax, %rdi			# X1
	movq	%rdi, %r8
	addq	%rax, %r8			# X2
	movq	%r8, %r9
	addq	%rax, %r9			# X3
	movq	\dstp(%rsp), %r10		# d0 = dstbase
	jmp	.Lcheck4\@

	# ---- 4-row blocks ------------------------------------------------
.Lcheck4\@:
	movq	(%rsp), %rax
	cmpq	$4, %rax
	jb	.Lrem\@
.Lblock\@:
	xorl	%r11d, %r11d			# jbo = 0
	movq	\rhsp(%rsp), %rcx		# rcur = RHS + jbo
.Lvec\@:
	leaq	32(%r11), %rax
	cmpq	%rdx, %rax
	ja	.Ltail\@			# while jbo+32 <= nbytes

	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax			# k = 0
.Lk4\@:
	vmovupd	(%rcx), %ymm4
	vbroadcastsd (%rsi,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vbroadcastsd (%rdi,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vbroadcastsd (%r8,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vbroadcastsd (%r9,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lk4\@
	subq	%rbp, %rcx			# rcur back to RHS+jbo

	movq	%r10, %rax
	vmovupd	%ymm0, (%rax,%r11)
	addq	%rdx, %rax
	vmovupd	%ymm1, (%rax,%r11)
	addq	%rdx, %rax
	vmovupd	%ymm2, (%rax,%r11)
	addq	%rdx, %rax
	vmovupd	%ymm3, (%rax,%r11)
	addq	$32, %r11
	addq	$32, %rcx
	jmp	.Lvec\@

	# ---- scalar tail columns (n mod 4), 4 rows -----------------------
.Ltail\@:
	cmpq	%r11, %rdx
	jbe	.Lendblk\@			# exit when jbo >= nbytes

	xorps	%xmm0, %xmm0			# row 0
	xorl	%eax, %eax
.Lsk0\@:
	movsd	(%rcx), %xmm1
	movsd	(%rsi,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lsk0\@
	subq	%rbp, %rcx
	movsd	%xmm0, (%r10,%r11)

	xorps	%xmm0, %xmm0			# row 1
	xorl	%eax, %eax
.Lsk1\@:
	movsd	(%rcx), %xmm1
	movsd	(%rdi,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lsk1\@
	subq	%rbp, %rcx
	leaq	(%r10,%rdx), %rax
	movsd	%xmm0, (%rax,%r11)

	xorps	%xmm0, %xmm0			# row 2
	xorl	%eax, %eax
.Lsk2\@:
	movsd	(%rcx), %xmm1
	movsd	(%r8,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lsk2\@
	subq	%rbp, %rcx
	leaq	(%r10,%rdx,2), %rax
	movsd	%xmm0, (%rax,%r11)

	xorps	%xmm0, %xmm0			# row 3
	xorl	%eax, %eax
.Lsk3\@:
	movsd	(%rcx), %xmm1
	movsd	(%r9,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lsk3\@
	subq	%rbp, %rcx
	leaq	(%r10,%rdx,2), %rax
	addq	%rdx, %rax
	movsd	%xmm0, (%rax,%r11)

	addq	$8, %r11
	addq	$8, %rcx
	jmp	.Ltail\@

.Lendblk\@:
	movq	\preg, %rax
	shlq	$5, %rax			# 32*p = advance for 4 LHS rows
	addq	%rax, %rsi
	addq	%rax, %rdi
	addq	%rax, %r8
	addq	%rax, %r9
	leaq	(%r10,%rdx,4), %r10		# d0 += 4*nbytes
	subq	$4, (%rsp)
	jmp	.Lcheck4\@

	# ---- single-row remainder ----------------------------------------
.Lrem\@:
.Lsrow\@:
	movq	(%rsp), %rax
	testq	%rax, %rax
	jz	.Ldone\@
	xorl	%r11d, %r11d
	movq	\rhsp(%rsp), %rcx
.Lsvec\@:
	leaq	32(%r11), %rax
	cmpq	%rdx, %rax
	ja	.Lstail\@

	vxorps	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lk1\@:
	vmovupd	(%rcx), %ymm4
	vbroadcastsd (%rsi,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lk1\@
	subq	%rbp, %rcx
	vmovupd	%ymm0, (%r10,%r11)
	addq	$32, %r11
	addq	$32, %rcx
	jmp	.Lsvec\@

.Lstail\@:
	cmpq	%r11, %rdx
	jbe	.Lsend\@
	xorps	%xmm0, %xmm0
	xorl	%eax, %eax
.Lsk\@:
	movsd	(%rcx), %xmm1
	movsd	(%rsi,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	%rdx, %rcx
	incq	%rax
	cmpq	\preg, %rax
	jb	.Lsk\@
	subq	%rbp, %rcx
	movsd	%xmm0, (%r10,%r11)
	addq	$8, %r11
	addq	$8, %rcx
	jmp	.Lstail\@

.Lsend\@:
	movq	\preg, %rax
	shlq	$3, %rax			# p*8 = LHS row stride
	addq	%rax, %rsi
	addq	%rdx, %r10			# d0 += nbytes
	decq	(%rsp)
	jmp	.Lsrow\@
.Ldone\@:
.endm

# ------------------------------------------------------------------
# mm3
#   in: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#       stack: +8 A, +16 B, +24 F, +32 C, +40 D, +48 G (from entry rsp)
#   stack layout in body (rsp = entry_rsp - 72):
#       [rsp+0]  row countdown           [rsp+8]  (spare)
#       [rsp+16] saved E pointer
#       [rsp+80] A  [rsp+88] B  [rsp+96] F
#       [rsp+104] C [rsp+112] D [rsp+120] G
# ------------------------------------------------------------------
mm3:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	pushq	%r9			# spill E pointer (its slot lands at rsp+16)
	subq	$16, %rsp

	movq	%rdi, %rbx		# ni
	movq	%rsi, %r12		# nj
	movq	%rdx, %r13		# nk
	movq	%rcx, %r14		# nl
	movq	%r8,  %r15		# nm

	# Phase 1: E (dst 16) = A (80) * B (88);  m=ni, n=nj, p=nk
	GEMM	16, 80, 88, %rbx, %r12, %r13

	# Phase 2: F (dst 96) = C (104) * D (112);  m=nj, n=nl, p=nm
	GEMM	96, 104, 112, %r12, %r14, %r15

	# Phase 3: G (dst 120) = E (16) * F (96);  m=ni, n=nl, p=nj
	GEMM	120, 16, 96, %rbx, %r14, %r12

	vzeroupper
	addq	$16, %rsp
	popq	%r9
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mm3, .-mm3
