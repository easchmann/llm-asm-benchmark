# mm3 - G = (A*B) * (C*D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# System V AMD64 ABI, GNU assembler (AT&T syntax).
#
# The three products are computed in turn with an i-k-j ("axpy") loop nest.
# The innermost j loop works on 4/8 doubles at a time with AVX (no AVX-512),
# and scalar code handles the remainders exactly, so no access ever leaves the
# arrays.  For every element the accumulators start at +0.0 and the products are
# added in increasing k order, exactly as in the reference C code, so the results
# are bit-identical.

	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$64, %rsp		# local frame (rbp-64 .. rbp-1)
	pushq	%rbx			# rbp-72
	pushq	%r12			# rbp-80
	pushq	%r13			# rbp-88
	pushq	%r14			# rbp-96
	pushq	%r15			# rbp-104

	# save the six register arguments inside the local frame
	movq	%rdi, -8(%rbp)		# ni
	movq	%rsi, -16(%rbp)		# nj
	movq	%rdx, -24(%rbp)		# nk
	movq	%rcx, -32(%rbp)		# nl
	movq	%r8,  -40(%rbp)		# nm
	movq	%r9,  -48(%rbp)		# E
	# stack arguments (relative to %rbp):
	#   16=A  24=B  32=F  40=C  48=D  56=G

# =====================================================================
# Phase 1 :  E (ni x nj) = A (ni x nk) * B (nk x nj)
# =====================================================================
	movq	-8(%rbp), %r12		# r12 = ni  (outer row count)
	movq	-16(%rbp), %r13		# r13 = nj  (column count)
	movq	-24(%rbp), %r14		# r14 = nk  (inner count)
	movq	16(%rbp), %r15		# r15 = A  (running row pointer)
	movq	24(%rbp), %r10		# r10 = B  (base of B)
	movq	-48(%rbp), %rbx		# rbx = E  (running row pointer)
	leaq	(,%r13,8), %r11		# r11 = 8*nj  (row stride)
	vxorpd	%ymm6, %ymm6, %ymm6	# zero for clearing
	xorl	%eax, %eax		# i = 0

.Lp1_row:
	cmpq	%r12, %rax
	jae	.Lp1_done

	# ---- zero the destination row E[i][0..nj) ----
	movq	%rbx, %rdi
	movq	%r13, %rsi
.Lp1_z8:
	cmpq	$8, %rsi
	jb	.Lp1_z4
	vmovupd	%ymm6, (%rdi)
	vmovupd	%ymm6, 32(%rdi)
	addq	$64, %rdi
	subq	$8, %rsi
	jmp	.Lp1_z8
.Lp1_z4:
	cmpq	$4, %rsi
	jb	.Lp1_zs
	vmovupd	%ymm6, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
.Lp1_zs:
	testq	%rsi, %rsi
	jz	.Lp1_zdone
	vmovsd	%xmm6, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lp1_zs
.Lp1_zdone:

	# ---- accumulate over k ----
	movq	%r10, %r8		# running pointer into B
	xorl	%r9d, %r9d		# k = 0
.Lp1_k:
	cmpq	%r14, %r9
	jae	.Lp1_kdone
	vbroadcastsd (%r15), %ymm3	# ymm3 = A[i][k] broadcast
	addq	$8, %r15
	movq	%rbx, %rdi		# destination write pointer
	movq	%r13, %rsi		# elements left

	cmpq	$8, %rsi
	jb	.Lp1_j4
.Lp1_j8:
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	(%r8), %ymm2
	vmovupd	32(%r8), %ymm7
	vmulpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %r8
	subq	$8, %rsi
	cmpq	$8, %rsi
	jae	.Lp1_j8
.Lp1_j4:
	cmpq	$4, %rsi
	jb	.Lp1_js
	vmovupd	(%rdi), %ymm0
	vmovupd	(%r8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %r8
	subq	$4, %rsi
.Lp1_js:
	testq	%rsi, %rsi
	jz	.Lp1_knext
.Lp1_j1:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%r8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rsi
	jnz	.Lp1_j1
.Lp1_knext:
	incq	%r9
	jmp	.Lp1_k
.Lp1_kdone:
	addq	%r11, %rbx		# next row of E
	incq	%rax
	jmp	.Lp1_row
.Lp1_done:

# =====================================================================
# Phase 2 :  F (nj x nl) = C (nj x nm) * D (nm x nl)
# =====================================================================
	movq	-16(%rbp), %r12		# r12 = nj  (outer row count)
	movq	-32(%rbp), %r13		# r13 = nl  (column count)
	movq	-40(%rbp), %r14		# r14 = nm  (inner count)
	movq	40(%rbp), %r15		# r15 = C  (running row pointer)
	movq	48(%rbp), %r10		# r10 = D  (base of D)
	movq	32(%rbp), %rbx		# rbx = F  (running row pointer)
	leaq	(,%r13,8), %r11		# r11 = 8*nl  (row stride)
	vxorpd	%ymm6, %ymm6, %ymm6	# zero for clearing
	xorl	%eax, %eax		# i = 0

.Lp2_row:
	cmpq	%r12, %rax
	jae	.Lp2_done

	movq	%rbx, %rdi
	movq	%r13, %rsi
.Lp2_z8:
	cmpq	$8, %rsi
	jb	.Lp2_z4
	vmovupd	%ymm6, (%rdi)
	vmovupd	%ymm6, 32(%rdi)
	addq	$64, %rdi
	subq	$8, %rsi
	jmp	.Lp2_z8
.Lp2_z4:
	cmpq	$4, %rsi
	jb	.Lp2_zs
	vmovupd	%ymm6, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
.Lp2_zs:
	testq	%rsi, %rsi
	jz	.Lp2_zdone
	vmovsd	%xmm6, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lp2_zs
.Lp2_zdone:

	movq	%r10, %r8		# running pointer into D
	xorl	%r9d, %r9d		# k = 0
.Lp2_k:
	cmpq	%r14, %r9
	jae	.Lp2_kdone
	vbroadcastsd (%r15), %ymm3	# ymm3 = C[i][k] broadcast
	addq	$8, %r15
	movq	%rbx, %rdi
	movq	%r13, %rsi

	cmpq	$8, %rsi
	jb	.Lp2_j4
.Lp2_j8:
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	(%r8), %ymm2
	vmovupd	32(%r8), %ymm7
	vmulpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %r8
	subq	$8, %rsi
	cmpq	$8, %rsi
	jae	.Lp2_j8
.Lp2_j4:
	cmpq	$4, %rsi
	jb	.Lp2_js
	vmovupd	(%rdi), %ymm0
	vmovupd	(%r8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %r8
	subq	$4, %rsi
.Lp2_js:
	testq	%rsi, %rsi
	jz	.Lp2_knext
.Lp2_j1:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%r8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rsi
	jnz	.Lp2_j1
.Lp2_knext:
	incq	%r9
	jmp	.Lp2_k
.Lp2_kdone:
	addq	%r11, %rbx		# next row of F
	incq	%rax
	jmp	.Lp2_row
.Lp2_done:

# =====================================================================
# Phase 3 :  G (ni x nl) = E (ni x nj) * F (nj x nl)
# =====================================================================
	movq	-8(%rbp), %r12		# r12 = ni  (outer row count)
	movq	-32(%rbp), %r13		# r13 = nl  (column count)
	movq	-16(%rbp), %r14		# r14 = nj  (inner count)
	movq	-48(%rbp), %r15		# r15 = E  (running row pointer)
	movq	32(%rbp), %r10		# r10 = F  (base of F)
	movq	56(%rbp), %rbx		# rbx = G  (running row pointer)
	leaq	(,%r13,8), %r11		# r11 = 8*nl  (row stride)
	vxorpd	%ymm6, %ymm6, %ymm6	# zero for clearing
	xorl	%eax, %eax		# i = 0

.Lp3_row:
	cmpq	%r12, %rax
	jae	.Lp3_done

	movq	%rbx, %rdi
	movq	%r13, %rsi
.Lp3_z8:
	cmpq	$8, %rsi
	jb	.Lp3_z4
	vmovupd	%ymm6, (%rdi)
	vmovupd	%ymm6, 32(%rdi)
	addq	$64, %rdi
	subq	$8, %rsi
	jmp	.Lp3_z8
.Lp3_z4:
	cmpq	$4, %rsi
	jb	.Lp3_zs
	vmovupd	%ymm6, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
.Lp3_zs:
	testq	%rsi, %rsi
	jz	.Lp3_zdone
	vmovsd	%xmm6, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lp3_zs
.Lp3_zdone:

	movq	%r10, %r8		# running pointer into F
	xorl	%r9d, %r9d		# k = 0
.Lp3_k:
	cmpq	%r14, %r9
	jae	.Lp3_kdone
	vbroadcastsd (%r15), %ymm3	# ymm3 = E[i][k] broadcast
	addq	$8, %r15
	movq	%rbx, %rdi
	movq	%r13, %rsi

	cmpq	$8, %rsi
	jb	.Lp3_j4
.Lp3_j8:
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	(%r8), %ymm2
	vmovupd	32(%r8), %ymm7
	vmulpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %r8
	subq	$8, %rsi
	cmpq	$8, %rsi
	jae	.Lp3_j8
.Lp3_j4:
	cmpq	$4, %rsi
	jb	.Lp3_js
	vmovupd	(%rdi), %ymm0
	vmovupd	(%r8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %r8
	subq	$4, %rsi
.Lp3_js:
	testq	%rsi, %rsi
	jz	.Lp3_knext
.Lp3_j1:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%r8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rsi
	jnz	.Lp3_j1
.Lp3_knext:
	incq	%r9
	jmp	.Lp3_k
.Lp3_kdone:
	addq	%r11, %rbx		# next row of G
	incq	%rax
	jmp	.Lp3_row
.Lp3_done:

# ------------------------------ epilogue ------------------------------
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	addq	$64, %rsp
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
