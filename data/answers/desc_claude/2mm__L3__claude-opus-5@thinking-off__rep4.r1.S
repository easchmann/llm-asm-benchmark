	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# rdi = ni, rsi = nj, rdx = nk, rcx = nl
# xmm0 = alpha, xmm1 = beta
# r8  = tmp, r9 = A, [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
#
# Stack frame (after prologue):
#   0(%rbp)    saved rbp
#   -8(%rbp)   saved rbx
#   -16(%rbp)  saved r12
#   -24(%rbp)  saved r13
#   -32(%rbp)  saved r14
#   -40(%rbp)  saved r15
#   -48 .. -136(%rbp)  locals

#define L_NI   -48
#define L_NJ   -56
#define L_NK   -64
#define L_NL   -72
#define L_TMP  -80
#define L_A    -88
#define L_B    -96
#define L_C    -104
#define L_D    -112
#define L_ALF  -120
#define L_BET  -128

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx			# -8(%rbp)
	push	%r12			# -16(%rbp)
	push	%r13			# -24(%rbp)
	push	%r14			# -32(%rbp)
	push	%r15			# -40(%rbp)
	sub	$104, %rsp		# locals: -48(%rbp) .. -144(%rbp)

	# ---- stash arguments in local slots (below the saved regs) ----
	mov	%rdi, L_NI(%rbp)	# ni
	mov	%rsi, L_NJ(%rbp)	# nj
	mov	%rdx, L_NK(%rbp)	# nk
	mov	%rcx, L_NL(%rbp)	# nl
	mov	%r8,  L_TMP(%rbp)	# tmp
	mov	%r9,  L_A(%rbp)		# A
	mov	16(%rbp), %rax		# B
	mov	%rax, L_B(%rbp)
	mov	24(%rbp), %rax		# C
	mov	%rax, L_C(%rbp)
	mov	32(%rbp), %rax		# D
	mov	%rax, L_D(%rbp)
	vmovsd	%xmm0, L_ALF(%rbp)	# alpha
	vmovsd	%xmm1, L_BET(%rbp)	# beta

	vzeroupper

#=======================================================================
# Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#=======================================================================
	mov	L_NI(%rbp), %r15	# i counter = ni
	mov	L_TMP(%rbp), %r12	# tmp row pointer
	mov	L_A(%rbp), %r13		# A row pointer

.Lp1_row:
	#-------------------------------------------------------------
	# zero tmp row (nj doubles) at %r12
	#-------------------------------------------------------------
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	L_NJ(%rbp), %rcx	# nj
	xor	%rax, %rax
	mov	%rcx, %rdx
	and	$-4, %rdx		# nj rounded down to multiple of 4
	je	.Lzt_tail
.Lzt_v:
	vmovupd	%ymm0, (%r12,%rax,8)
	add	$4, %rax
	cmp	%rdx, %rax
	jb	.Lzt_v
.Lzt_tail:
	cmp	%rcx, %rax
	jae	.Lzt_done
.Lzt_s:
	vmovsd	%xmm0, (%r12,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jb	.Lzt_s
.Lzt_done:

	#-------------------------------------------------------------
	# for k in 0..nk-1:  tmp_row += A[i][k] * B[k][*]
	#-------------------------------------------------------------
	mov	L_NK(%rbp), %r14	# k counter = nk
	mov	L_B(%rbp), %rbx		# B row pointer (row k)
	xor	%r10, %r10		# k index

.Lp1_k:
	vbroadcastsd	(%r13,%r10,8), %ymm3	# a = A[i][k]

	mov	L_NJ(%rbp), %rcx	# nj
	xor	%rax, %rax
	mov	%rcx, %rdx
	and	$-16, %rdx
	je	.Lp1_j4

.Lp1_j16:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmovupd	32(%rbx,%rax,8), %ymm5
	vmovupd	64(%rbx,%rax,8), %ymm6
	vmovupd	96(%rbx,%rax,8), %ymm7
	vmovupd	(%r12,%rax,8), %ymm8
	vmovupd	32(%r12,%rax,8), %ymm9
	vmovupd	64(%r12,%rax,8), %ymm10
	vmovupd	96(%r12,%rax,8), %ymm11
	vmulpd	%ymm3, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm9, %ymm9
	vaddpd	%ymm6, %ymm10, %ymm10
	vaddpd	%ymm7, %ymm11, %ymm11
	vmovupd	%ymm8, (%r12,%rax,8)
	vmovupd	%ymm9, 32(%r12,%rax,8)
	vmovupd	%ymm10, 64(%r12,%rax,8)
	vmovupd	%ymm11, 96(%r12,%rax,8)
	add	$16, %rax
	cmp	%rdx, %rax
	jb	.Lp1_j16

.Lp1_j4:
	mov	%rcx, %rdx
	and	$-4, %rdx
	cmp	%rdx, %rax
	jae	.Lp1_j1
.Lp1_j4l:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmovupd	(%r12,%rax,8), %ymm8
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	vmovupd	%ymm8, (%r12,%rax,8)
	add	$4, %rax
	cmp	%rdx, %rax
	jb	.Lp1_j4l

.Lp1_j1:
	cmp	%rcx, %rax
	jae	.Lp1_jdone
.Lp1_j1l:
	vmovsd	(%rbx,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%r12,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jb	.Lp1_j1l
.Lp1_jdone:

	# advance B to next row: B += nj
	lea	(%rbx,%rcx,8), %rbx
	add	$1, %r10
	sub	$1, %r14
	jne	.Lp1_k

	#-------------------------------------------------------------
	# scale tmp row by alpha
	#-------------------------------------------------------------
	vbroadcastsd	L_ALF(%rbp), %ymm3
	mov	L_NJ(%rbp), %rcx	# nj
	xor	%rax, %rax
	mov	%rcx, %rdx
	and	$-4, %rdx
	je	.Lsc_tail
.Lsc_v:
	vmovupd	(%r12,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%rax,8)
	add	$4, %rax
	cmp	%rdx, %rax
	jb	.Lsc_v
.Lsc_tail:
	cmp	%rcx, %rax
	jae	.Lsc_done
.Lsc_s:
	vmovsd	(%r12,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jb	.Lsc_s
.Lsc_done:

	# next row:  tmp += nj,  A += nk
	lea	(%r12,%rcx,8), %r12
	mov	L_NK(%rbp), %rax
	lea	(%r13,%rax,8), %r13
	sub	$1, %r15
	jne	.Lp1_row

#=======================================================================
# Phase 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
#=======================================================================
	mov	L_NI(%rbp), %r15	# i counter = ni
	mov	L_TMP(%rbp), %r12	# tmp row pointer
	mov	L_D(%rbp), %r13		# D row pointer

.Lp2_row:
	#-------------------------------------------------------------
	# scale D row by beta  (nl doubles at %r13)
	#-------------------------------------------------------------
	vbroadcastsd	L_BET(%rbp), %ymm3
	mov	L_NL(%rbp), %rcx	# nl
	xor	%rax, %rax
	mov	%rcx, %rdx
	and	$-4, %rdx
	je	.Lbd_tail
.Lbd_v:
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4, %rax
	cmp	%rdx, %rax
	jb	.Lbd_v
.Lbd_tail:
	cmp	%rcx, %rax
	jae	.Lbd_done
.Lbd_s:
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jb	.Lbd_s
.Lbd_done:

	#-------------------------------------------------------------
	# for j in 0..nj-1:  D_row += tmp[i][j] * C[j][*]
	#-------------------------------------------------------------
	mov	L_NJ(%rbp), %r14	# j counter = nj
	mov	L_C(%rbp), %rbx		# C row pointer (row j)
	xor	%r10, %r10		# j index

.Lp2_j:
	vbroadcastsd	(%r12,%r10,8), %ymm3	# t = tmp[i][j]

	mov	L_NL(%rbp), %rcx	# nl
	xor	%rax, %rax
	mov	%rcx, %rdx
	and	$-16, %rdx
	je	.Lp2_l4

.Lp2_l16:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmovupd	32(%rbx,%rax,8), %ymm5
	vmovupd	64(%rbx,%rax,8), %ymm6
	vmovupd	96(%rbx,%rax,8), %ymm7
	vmovupd	(%r13,%rax,8), %ymm8
	vmovupd	32(%r13,%rax,8), %ymm9
	vmovupd	64(%r13,%rax,8), %ymm10
	vmovupd	96(%r13,%rax,8), %ymm11
	vmulpd	%ymm3, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm9, %ymm9
	vaddpd	%ymm6, %ymm10, %ymm10
	vaddpd	%ymm7, %ymm11, %ymm11
	vmovupd	%ymm8, (%r13,%rax,8)
	vmovupd	%ymm9, 32(%r13,%rax,8)
	vmovupd	%ymm10, 64(%r13,%rax,8)
	vmovupd	%ymm11, 96(%r13,%rax,8)
	add	$16, %rax
	cmp	%rdx, %rax
	jb	.Lp2_l16

.Lp2_l4:
	mov	%rcx, %rdx
	and	$-4, %rdx
	cmp	%rdx, %rax
	jae	.Lp2_l1
.Lp2_l4l:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmovupd	(%r13,%rax,8), %ymm8
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	vmovupd	%ymm8, (%r13,%rax,8)
	add	$4, %rax
	cmp	%rdx, %rax
	jb	.Lp2_l4l

.Lp2_l1:
	cmp	%rcx, %rax
	jae	.Lp2_ldone
.Lp2_l1l:
	vmovsd	(%rbx,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jb	.Lp2_l1l
.Lp2_ldone:

	# advance C to next row: C += nl
	lea	(%rbx,%rcx,8), %rbx
	add	$1, %r10
	sub	$1, %r14
	jne	.Lp2_j

	# next row: tmp += nj, D += nl
	mov	L_NJ(%rbp), %rax
	lea	(%r12,%rax,8), %r12
	lea	(%r13,%rcx,8), %r13
	sub	$1, %r15
	jne	.Lp2_row

	vzeroupper
	add	$104, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
