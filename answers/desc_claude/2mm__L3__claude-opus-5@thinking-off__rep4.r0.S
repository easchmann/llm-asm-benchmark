	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# rdi = ni, rsi = nj, rdx = nk, rcx = nl
# xmm0 = alpha, xmm1 = beta
# r8  = tmp, r9 = A, [rsp+8] = B, [rsp+16] = C, [rsp+24] = D

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$120, %rsp

	# ---- stash arguments in local slots ----
	mov	%rdi, -8(%rbp)		# ni
	mov	%rsi, -16(%rbp)		# nj
	mov	%rdx, -24(%rbp)		# nk
	mov	%rcx, -32(%rbp)		# nl
	mov	%r8,  -40(%rbp)		# tmp
	mov	%r9,  -48(%rbp)		# A
	mov	16(%rbp), %rax		# B
	mov	%rax, -56(%rbp)
	mov	24(%rbp), %rax		# C
	mov	%rax, -64(%rbp)
	mov	32(%rbp), %rax		# D
	mov	%rax, -72(%rbp)
	vmovsd	%xmm0, -80(%rbp)	# alpha
	vmovsd	%xmm1, -88(%rbp)	# beta

	vzeroupper

#=======================================================================
# Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#=======================================================================
	mov	-8(%rbp), %r15		# i counter = ni
	mov	-40(%rbp), %r12		# tmp row pointer
	mov	-48(%rbp), %r13		# A row pointer

.Lp1_row:
	#-------------------------------------------------------------
	# zero tmp row (nj doubles) at %r12
	#-------------------------------------------------------------
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	-16(%rbp), %rcx		# nj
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
	mov	-24(%rbp), %r14		# k counter = nk
	mov	-56(%rbp), %rbx		# B row pointer (row k)
	xor	%r10, %r10		# k index

.Lp1_k:
	vbroadcastsd	(%r13,%r10,8), %ymm3	# a = A[i][k]

	mov	-16(%rbp), %rcx		# nj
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
	vbroadcastsd	-80(%rbp), %ymm3
	mov	-16(%rbp), %rcx		# nj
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
	mov	-24(%rbp), %rax
	lea	(%r13,%rax,8), %r13
	sub	$1, %r15
	jne	.Lp1_row

#=======================================================================
# Phase 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
#=======================================================================
	mov	-8(%rbp), %r15		# i counter = ni
	mov	-40(%rbp), %r12		# tmp row pointer
	mov	-72(%rbp), %r13		# D row pointer

.Lp2_row:
	#-------------------------------------------------------------
	# scale D row by beta  (nl doubles at %r13)
	#-------------------------------------------------------------
	vbroadcastsd	-88(%rbp), %ymm3
	mov	-32(%rbp), %rcx		# nl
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
	mov	-16(%rbp), %r14		# j counter = nj
	mov	-64(%rbp), %rbx		# C row pointer (row j)
	xor	%r10, %r10		# j index

.Lp2_j:
	vbroadcastsd	(%r12,%r10,8), %ymm3	# t = tmp[i][j]

	mov	-32(%rbp), %rcx		# nl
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
	mov	-16(%rbp), %rax
	lea	(%r12,%rax,8), %r12
	lea	(%r13,%rcx,8), %r13
	sub	$1, %r15
	jne	.Lp2_row

	vzeroupper
	add	$120, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
