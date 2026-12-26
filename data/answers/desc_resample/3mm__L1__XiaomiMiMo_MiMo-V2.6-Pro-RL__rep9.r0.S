# mm3:  G = (A*B) * (C*D)                     (all doubles, row-major)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
#   A : ni x nk      B : nk x nj      E : ni x nj   (scratch)
#   C : nj x nm      D : nm x nl      F : nj x nl   (scratch)
#                                  G : ni x nl   (output)
#
# Frame layout (rbp relative):
#   -48 ni  -56 nj  -64 nk  -72 nl  -80 nm
#   -88 E   -96 A  -104 B  -112 F  -120 C  -128 D  -136 G
#   -144 rows4  -152 cols8  -160 i  -168 j  -176 i_end  -184 j_end
#
# Each product is computed in 4 x 8 tiles: four rows of the result are
# accumulated in eight ymm registers while k runs through the full
# reduction.  The small leftovers (<= 3 rows and <= 7 columns) are done
# with a scalar kernel.

	.text
	.globl	mm3
	.type	mm3, @function

# --------------------------------------------------------------------
# CUT : scalar clean-up of the rectangle rows [i,i_end) x cols [j,j_end)
#
# requires at entry the state set up by MMUL:
#   rax = A row stride (bytes), rdx = B/D row stride (bytes)
#   rsi = inner size (k count), r9/r10/r11 = A/B/D
# bounds live in -160/-168/-176/-184(%rbp)
# --------------------------------------------------------------------
	.macro	CUT
	movq	-160(%rbp), %r12			# i
.Lcut_i\@:
	cmpq	-176(%rbp), %r12			# i < i_end ?
	jge	.Lcut_done\@

	movq	%r12, %rdi
	imulq	%rax, %rdi
	addq	%r9, %rdi
	movq	%rdi, %r14				# a_row = A + i*inner
	movq	%r12, %rdi
	imulq	%rdx, %rdi
	addq	%r11, %rdi
	movq	%rdi, %r15				# d_row = D + i*cols

	movq	-168(%rbp), %r13			# j
.Lcut_j\@:
	cmpq	-184(%rbp), %r13			# j < j_end ?
	jge	.Lcut_more\@

	movq	%r14, %rdi				# a pointer
	leaq	(%r10,%r13,8), %rbx			# b pointer
	movq	%rsi, %rcx				# k counter
	vxorpd	%xmm0, %xmm0, %xmm0
.Lcut_k\@:
	vmovsd	(%rdi), %xmm1
	vmovsd	(%rbx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rdi
	addq	%rdx, %rbx
	decq	%rcx
	jne	.Lcut_k\@

	leaq	(%r15,%r13,8), %rbx
	vmovsd	%xmm0, (%rbx)
	incq	%r13
	jmp	.Lcut_j\@

.Lcut_more\@:
	incq	%r12
	jmp	.Lcut_i\@
.Lcut_done\@:
	.endm

# --------------------------------------------------------------------
# MMUL : D(rows x cols) = A(rows x inner) * B(inner x cols)
#        rowsl/innerl/colsl = slots holding the sizes
#        al/bl/dl           = slots holding the three pointers
# --------------------------------------------------------------------
	.macro	MMUL	rowsl, innerl, colsl, al, bl, dl

	# ---- constants for this product ------------------------------
	movq	\rowsl(%rbp), %r8		# rows
	movq	\innerl(%rbp), %rsi		# inner (k)
	movq	\colsl(%rbp), %rcx		# cols
	movq	\al(%rbp), %r9			# A
	movq	\bl(%rbp), %r10			# B
	movq	\dl(%rbp), %r11			# D
	leaq	(,%rcx,8), %rdx			# row stride of B and D
	leaq	(,%rsi,8), %rax			# row stride of A

	movq	%r8, %rbx
	andq	$-4, %rbx			# rows4 = rows & ~3
	movq	%rbx, -144(%rbp)
	movq	%rcx, %rbx
	andq	$-8, %rbx			# cols8 = cols & ~7
	movq	%rbx, -152(%rbp)

	# ---- 4 x 8 tiles --------------------------------------------
	movq	$0, -160(%rbp)			# ib = 0
.Lmm_row\@:
	movq	-160(%rbp), %rbx
	cmpq	-144(%rbp), %rbx		# ib < rows4 ?
	jge	.Lmm_row_done\@
	movq	$0, -168(%rbp)			# jb = 0

.Lmm_col\@:
	movq	-168(%rbp), %r12
	cmpq	-152(%rbp), %r12		# jb < cols8 ?
	jge	.Lmm_col_done\@

	# a0..a3 : pointers to the four rows of A
	movq	-160(%rbp), %rdi
	imulq	%rax, %rdi
	addq	%r9, %rdi
	movq	%rdi, %r12			# a0
	addq	%rax, %rdi
	movq	%rdi, %r13			# a1
	addq	%rax, %rdi
	movq	%rdi, %r14			# a2
	addq	%rax, %rdi
	movq	%rdi, %r15			# a3

	# b pointer : first element of the 8 wide band of B for jb
	movq	-168(%rbp), %rdi
	leaq	(%r10,%rdi,8), %rdi

	# accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

	movq	%rsi, %rbx			# k counter
.Lmm_k\@:
	vmovupd	(%rdi), %ymm12			# B[k][jb .. jb+3]
	vmovupd	32(%rdi), %ymm13		# B[k][jb+4 .. jb+7]

	vbroadcastsd	(%r12), %ymm8		# a0
	vbroadcastsd	(%r13), %ymm9		# a1
	vbroadcastsd	(%r14), %ymm10		# a2
	vbroadcastsd	(%r15), %ymm11		# a3

	vmulpd	%ymm12, %ymm8, %ymm14
	vaddpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm13, %ymm8, %ymm14
	vaddpd	%ymm14, %ymm1, %ymm1

	vmulpd	%ymm12, %ymm9, %ymm14
	vaddpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm13, %ymm9, %ymm14
	vaddpd	%ymm14, %ymm3, %ymm3

	vmulpd	%ymm12, %ymm10, %ymm14
	vaddpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm13, %ymm10, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5

	vmulpd	%ymm12, %ymm11, %ymm14
	vaddpd	%ymm14, %ymm6, %ymm6
	vmulpd	%ymm13, %ymm11, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7

	addq	$8, %r12
	addq	$8, %r13
	addq	$8, %r14
	addq	$8, %r15
	addq	%rdx, %rdi
	decq	%rbx
	jne	.Lmm_k\@

	# ---- store the 4 x 8 tile -----------------------------------
	movq	-160(%rbp), %rdi
	imulq	%rdx, %rdi
	addq	%r11, %rdi
	movq	-168(%rbp), %rbx
	leaq	(%rdi,%rbx,8), %rdi		# D[ib][jb]

	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	%rdx, %rdi
	vmovupd	%ymm2, (%rdi)
	vmovupd	%ymm3, 32(%rdi)
	addq	%rdx, %rdi
	vmovupd	%ymm4, (%rdi)
	vmovupd	%ymm5, 32(%rdi)
	addq	%rdx, %rdi
	vmovupd	%ymm6, (%rdi)
	vmovupd	%ymm7, 32(%rdi)

	addq	$8, -168(%rbp)			# jb += 8
	jmp	.Lmm_col\@

.Lmm_col_done\@:
	addq	$4, -160(%rbp)			# ib += 4
	jmp	.Lmm_row\@

.Lmm_row_done\@:

	# ---- right edge :  all rows x [cols8, cols) ----------------
	movq	$0, -160(%rbp)			# i = 0
	movq	%r8, -176(%rbp)			# i_end = rows
	movq	-152(%rbp), %rbx
	movq	%rbx, -168(%rbp)		# j = cols8
	movq	%rcx, -184(%rbp)		# j_end = cols
	CUT

	# ---- bottom edge : [rows4, rows) x [0, cols8) --------------
	movq	-144(%rbp), %rbx
	movq	%rbx, -160(%rbp)		# i = rows4
	movq	%r8, -176(%rbp)			# i_end = rows
	movq	$0, -168(%rbp)			# j = 0
	movq	-152(%rbp), %rbx
	movq	%rbx, -184(%rbp)		# j_end = cols8
	CUT

	.endm

# --------------------------------------------------------------------
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$152, %rsp

	movq	%rdi, -48(%rbp)			# ni
	movq	%rsi, -56(%rbp)			# nj
	movq	%rdx, -64(%rbp)			# nk
	movq	%rcx, -72(%rbp)			# nl
	movq	%r8,  -80(%rbp)			# nm
	movq	%r9,  -88(%rbp)			# E

	movq	16(%rbp), %rax			# A
	movq	%rax, -96(%rbp)
	movq	24(%rbp), %rax			# B
	movq	%rax, -104(%rbp)
	movq	32(%rbp), %rax			# F
	movq	%rax, -112(%rbp)
	movq	40(%rbp), %rax			# C
	movq	%rax, -120(%rbp)
	movq	48(%rbp), %rax			# D
	movq	%rax, -128(%rbp)
	movq	56(%rbp), %rax			# G
	movq	%rax, -136(%rbp)

	# E (ni x nj) = A (ni x nk) * B (nk x nj)
	MMUL	-48, -64, -56, -96, -104, -88

	# F (nj x nl) = C (nj x nm) * D (nm x nl)
	MMUL	-56, -80, -72, -120, -128, -112

	# G (ni x nl) = E (ni x nj) * F (nj x nl)
	MMUL	-48, -56, -72, -88, -112, -136

	vzeroupper

	addq	$152, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
