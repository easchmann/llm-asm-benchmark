	.file	"mm3.S"
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
#   G = (A*B)(C*D)          A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
#                           E (ni x nj) holds A*B, F (nj x nl) holds C*D
#                           G (ni x nl) is the result
#   All matrices are row major.  E and F are scratch, G is written only.
#
# The heart of the routine is the macro "gemm", which computes
#       Z (P x R) = X (P x Q) * Y (Q x R)
# and is expanded three times (E = A*B, F = C*D, G = E*F).
#
# The triple product is computed in a style similar to a level‑3 BLAS
# routine: the column dimension of the result is cut into chunks of 256
# doubles, and inside a chunk each output row is computed one 8 element
# group at a time, accumulating over k with two AVX accumulators (the
# remaining 4/2/1 elements of a chunk are handled with 4 / 2 / 1 element
# kernels).  Only VEX encoded AVX instructions are used (no AVX‑512, no
# FMA, so it also runs on AVX-only CPUs).
#
# Stack layout after the prologue (6 pushes + sub $80,%rsp, 128 bytes):
#        0(%rsp)  : gemm temp : Y cursor of the next column block
#        8(%rsp)  : gemm temp : Z cursor of the next column block
#       16(%rsp)  : gemm temp : bytes of a row still to be covered
#       24(%rsp)  : E
#       32(%rsp)  : ni      40(%rsp) : nj    48(%rsp) : nk
#       56(%rsp)  : nl      64(%rsp) : nm
#      136(%rsp)  : A      144(%rsp) : B    152(%rsp) : F
#      160(%rsp)  : C      168(%rsp) : D    176(%rsp) : G
#

	.set	T_YCOL,		0
	.set	T_ZCOL,		8
	.set	T_COLLEFT,	16
	.set	T_E,		24
	.set	T_NI,		32
	.set	T_NJ,		40
	.set	T_NK,		48
	.set	T_NL,		56
	.set	T_NM,		64

	.set	ARG_A,		136
	.set	ARG_B,		144
	.set	ARG_F,		152
	.set	ARG_C,		160
	.set	ARG_D,		168
	.set	ARG_G,		176

	.text

#----------------------------------------------------------------
# gemm  :  Z (P x R) = X (P x Q) * Y (Q x R)
# In:  r8 = Z, r9 = X, r10 = Y, r11 = P, rdi = Q, rsi = R
# Every register may be clobbered by the macro (no function calls).
#----------------------------------------------------------------
	.macro gemm

	movq	%rsi, %r14
	shlq	$3, %r14			# r14 = R*8 : row stride of Z and of Y
	movq	%rdi, %r15
	shlq	$3, %r15			# r15 = Q*8 : row stride of X
	movq	%r10, T_YCOL(%rsp)		# Y pointer of the next column block
	movq	%r8,  T_ZCOL(%rsp)		# Z pointer of the next column block
	movq	%r14, T_COLLEFT(%rsp)		# bytes of one row still to be done
	movq	%r9,  %rax			# rax = current row of X
	movq	%r11, %r9			# r9  = rows left

	# ---- column blocking ----
.Lcolm\@:
	movq	T_COLLEFT(%rsp), %rdi
	testq	%rdi, %rdi
	jz	.Lgmdone\@
	cmpq	$2048, %rdi			# 256 doubles per column block
	jbe	.Lseg\@
	movq	$2048, %rdi
.Lseg\@:
	subq	%rdi, T_COLLEFT(%rsp)		# colleft -= seg
	movq	T_YCOL(%rsp), %rdx		# rdx = Y row 0 of this block
	addq	%rdi, T_YCOL(%rsp)
	movq	T_ZCOL(%rsp), %rbp		# rbp = Z row 0 of this block
	addq	%rdi, T_ZCOL(%rsp)
	movq	%r11, %r9			# rows left = P

	# ---- one row of the output block ----
.Lrow\@:
	testq	%r9, %r9
	jz	.Lcolm\@			# next column block
	decq	%r9
	movq	%rbp, %rbx			# rbx = zp  (cursor in the Z row)
	movq	%rdx, %rsi			# rsi = yp  (cursor in the Y block)
	leaq	(%rbp,%rdi), %rcx		# rcx = zend
	leaq	(%rax,%r15), %r8		# r8  = end of the X row

	# ---- output groups of 8 / 4 / 2 / 1 doubles ----
.Lgrp\@:
	movq	%rcx, %r10
	subq	%rbx, %r10			# bytes left in this row segment
	jz	.Lrowend\@
	cmpq	$64, %r10
	jae	.Lb8\@
	cmpq	$32, %r10
	jae	.Lb4\@
	cmpq	$16, %r10
	jae	.Lb2\@

	# ---------------- 1 element ----------------
.Lb1\@:
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%rax, %r12			# xp  = X row
	movq	%rsi, %r13			# yvk = yp
.Lk1\@:
	vmovsd	(%r12), %xmm0			# a = X[i][k]
	vmovsd	(%r13), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	addq	$8, %r12
	addq	%r14, %r13
	cmpq	%r8, %r12
	jne	.Lk1\@
	vmovsd	%xmm3, (%rbx)
	addq	$8, %rbx
	addq	$8, %rsi
	jmp	.Lgrp\@

	# ---------------- 2 elements ----------------
.Lb2\@:
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%rax, %r12
	movq	%rsi, %r13
.Lk2\@:
	vbroadcastsd (%r12), %xmm0
	vmovupd	(%r13), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	addq	$8, %r12
	addq	%r14, %r13
	cmpq	%r8, %r12
	jne	.Lk2\@
	vmovupd	%xmm3, (%rbx)
	addq	$16, %rbx
	addq	$16, %rsi
	jmp	.Lgrp\@

	# ---------------- 4 elements ----------------
.Lb4\@:
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	%rax, %r12
	movq	%rsi, %r13
.Lk4\@:
	vbroadcastsd (%r12), %ymm0		# a = X[i][k], all lanes
	vmovupd	(%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	addq	$8, %r12
	addq	%r14, %r13
	cmpq	%r8, %r12
	jne	.Lk4\@
	vmovupd	%ymm3, (%rbx)
	addq	$32, %rbx
	addq	$32, %rsi
	jmp	.Lgrp\@

	# ---------------- 8 elements (two accumulators) ----------------
.Lb8\@:
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	movq	%rax, %r12
	movq	%rsi, %r13
.Lk8\@:
	vbroadcastsd (%r12), %ymm0		# a = X[i][k]
	vmovupd	(%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	32(%r13), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	addq	$8, %r12
	addq	%r14, %r13
	cmpq	%r8, %r12
	jne	.Lk8\@
	vmovupd	%ymm3, (%rbx)
	vmovupd	%ymm4, 32(%rbx)
	addq	$64, %rbx
	addq	$64, %rsi
	jmp	.Lgrp\@

	# ---- next row of the current block ----
.Lrowend\@:
	addq	%r14, %rbp			# next Z row
	addq	%r15, %rax			# next X row
	jmp	.Lrow\@

.Lgmdone\@:
	.endm

#----------------------------------------------------------------
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$80, %rsp

	movq	%rdi, T_NI(%rsp)		# keep the sizes
	movq	%rsi, T_NJ(%rsp)
	movq	%rdx, T_NK(%rsp)
	movq	%rcx, T_NL(%rsp)
	movq	%r8,  T_NM(%rsp)
	movq	%r9,  T_E(%rsp)

	# ---- E = A * B      (ni x nk)(nk x nj) -> ni x nj ----
	movq	%r9, %r8			# Z = E
	movq	ARG_A(%rsp), %r9		# X = A
	movq	ARG_B(%rsp), %r10		# Y = B
	movq	T_NI(%rsp), %r11		# P = ni
	movq	T_NK(%rsp), %rdi		# Q = nk
	movq	T_NJ(%rsp), %rsi		# R = nj
	gemm

	# ---- F = C * D      (nj x nm)(nm x nl) -> nj x nl ----
	movq	ARG_F(%rsp), %r8		# Z = F
	movq	ARG_C(%rsp), %r9		# X = C
	movq	ARG_D(%rsp), %r10		# Y = D
	movq	T_NJ(%rsp), %r11		# P = nj
	movq	T_NM(%rsp), %rdi		# Q = nm
	movq	T_NL(%rsp), %rsi		# R = nl
	gemm

	# ---- G = E * F      (ni x nj)(nj x nl) -> ni x nl ----
	movq	ARG_G(%rsp), %r8		# Z = G
	movq	T_E(%rsp), %r9			# X = E
	movq	ARG_F(%rsp), %r10		# Y = F
	movq	T_NI(%rsp), %r11		# P = ni
	movq	T_NJ(%rsp), %rdi		# Q = nj
	movq	T_NL(%rsp), %rsi		# R = nl
	gemm

	vzeroupper
	addq	$80, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
