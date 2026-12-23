	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# rdi=ni  rsi=nj  rdx=nk  rcx=nl
# xmm0=alpha  xmm1=beta
# r8=tmp  r9=A  [rsp+8]=B  [rsp+16]=C  [rsp+24]=D

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$120, %rsp

	# stash parameters on our frame
	mov	%rdi, -8(%rbp)		# ni
	mov	%rsi, -16(%rbp)		# nj
	mov	%rdx, -24(%rbp)		# nk
	mov	%rcx, -32(%rbp)		# nl
	mov	%r8,  -40(%rbp)		# tmp
	mov	%r9,  -48(%rbp)		# A
	mov	16(%rbp), %rax
	mov	%rax, -56(%rbp)		# B
	mov	24(%rbp), %rax
	mov	%rax, -64(%rbp)		# C
	mov	32(%rbp), %rax
	mov	%rax, -72(%rbp)		# D
	vmovsd	%xmm0, -80(%rbp)	# alpha
	vmovsd	%xmm1, -88(%rbp)	# beta

	test	%rdi, %rdi
	jle	.Ldone
	test	%rsi, %rsi
	jle	.Lphase2_prep		# nj<=0 -> tmp*C == 0, just scale D
	test	%rdx, %rdx
	jle	.Lzero_tmp_only		# nk<=0 -> tmp = 0

#######################################################################
# Phase 1: tmp = alpha * A * B
#######################################################################
	xor	%r12, %r12		# i = 0
.Lp1_i:
	# tmp_row = tmp + i*nj
	mov	-40(%rbp), %r13
	mov	%r12, %rax
	imul	-16(%rbp), %rax
	lea	(%r13,%rax,8), %r13	# r13 = &tmp[i][0]

	# zero tmp row
	mov	-16(%rbp), %rcx		# nj
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%rax, %rax
	mov	%rcx, %rbx
	and	$-4, %rbx
	cmp	$4, %rcx
	jl	.Lp1_zrem
.Lp1_z4:
	vmovupd	%ymm2, (%r13,%rax,8)
	add	$4, %rax
	cmp	%rbx, %rax
	jl	.Lp1_z4
.Lp1_zrem:
	cmp	%rcx, %rax
	jge	.Lp1_zdone
.Lp1_z1:
	vmovsd	%xmm0, (%r13,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jl	.Lp1_z1
.Lp1_zdone:

	# A row base: r14 = &A[i][0]
	mov	-48(%rbp), %r14
	mov	%r12, %rax
	imul	-24(%rbp), %rax		# i*nk
	lea	(%r14,%rax,8), %r14

	mov	-56(%rbp), %r15		# r15 = &B[0][0]  (advances by nj each k)
	xor	%r10, %r10		# k = 0
.Lp1_k:
	# s = alpha * A[i][k]
	vmovsd	(%r14,%r10,8), %xmm0
	vmulsd	-80(%rbp), %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm3

	mov	-16(%rbp), %rcx		# nj
	mov	%rcx, %rbx
	and	$-4, %rbx
	xor	%rax, %rax
	cmp	$4, %rcx
	jl	.Lp1_jrem
.Lp1_j4:
	vmovupd	(%r15,%rax,8), %ymm4
	vmovupd	(%r13,%rax,8), %ymm5
	vfmadd132pd %ymm3, %ymm5, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4, %rax
	cmp	%rbx, %rax
	jl	.Lp1_j4
.Lp1_jrem:
	cmp	%rcx, %rax
	jge	.Lp1_jdone
.Lp1_j1:
	vmovsd	(%r15,%rax,8), %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vfmadd132sd %xmm0, %xmm5, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jl	.Lp1_j1
.Lp1_jdone:

	mov	-16(%rbp), %rax
	lea	(%r15,%rax,8), %r15	# B row advance
	add	$1, %r10
	cmp	-24(%rbp), %r10
	jl	.Lp1_k

	add	$1, %r12
	cmp	-8(%rbp), %r12
	jl	.Lp1_i
	jmp	.Lphase2_prep

#######################################################################
# nk <= 0 : tmp = 0 (so contribution is zero); still need D scaling
#######################################################################
.Lzero_tmp_only:
	mov	-40(%rbp), %r13
	mov	-8(%rbp), %rax
	imul	-16(%rbp), %rax		# ni*nj elements
	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%r10, %r10
	mov	%rax, %rbx
	and	$-4, %rbx
	cmp	$4, %rax
	jl	.Lzt_rem
.Lzt_4:
	vmovupd	%ymm2, (%r13,%r10,8)
	add	$4, %r10
	cmp	%rbx, %r10
	jl	.Lzt_4
.Lzt_rem:
	cmp	%rax, %r10
	jge	.Lphase2_prep
.Lzt_1:
	vmovsd	%xmm2, (%r13,%r10,8)
	add	$1, %r10
	cmp	%rax, %r10
	jl	.Lzt_1
	jmp	.Lphase2_prep

#######################################################################
# Phase 2: D = tmp * C + beta * D
#######################################################################
.Lphase2_prep:
	mov	-32(%rbp), %rax		# nl
	test	%rax, %rax
	jle	.Ldone

	vbroadcastsd -88(%rbp), %ymm6	# beta in all lanes
	vmovsd	-88(%rbp), %xmm7	# beta scalar

	xor	%r12, %r12		# i = 0
.Lp2_i:
	# D row: rbx = &D[i][0]
	mov	-72(%rbp), %rbx
	mov	%r12, %rax
	imul	-32(%rbp), %rax
	lea	(%rbx,%rax,8), %rbx

	# D row *= beta
	mov	-32(%rbp), %rcx		# nl
	mov	%rcx, %r11
	and	$-4, %r11
	xor	%rax, %rax
	cmp	$4, %rcx
	jl	.Lp2_srem
.Lp2_s4:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx,%rax,8)
	add	$4, %rax
	cmp	%r11, %rax
	jl	.Lp2_s4
.Lp2_srem:
	cmp	%rcx, %rax
	jge	.Lp2_sdone
.Lp2_s1:
	vmovsd	(%rbx,%rax,8), %xmm4
	vmulsd	%xmm7, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jl	.Lp2_s1
.Lp2_sdone:

	mov	-16(%rbp), %rax		# nj
	test	%rax, %rax
	jle	.Lp2_inext

	# tmp row base: r13 = &tmp[i][0]
	mov	-40(%rbp), %r13
	mov	%r12, %rax
	imul	-16(%rbp), %rax
	lea	(%r13,%rax,8), %r13

	mov	-64(%rbp), %r15		# &C[0][0]
	xor	%r10, %r10		# j = 0
.Lp2_j:
	vmovsd	(%r13,%r10,8), %xmm0	# t = tmp[i][j]
	vbroadcastsd %xmm0, %ymm3

	mov	-32(%rbp), %rcx		# nl
	mov	%rcx, %r11
	and	$-4, %r11
	xor	%rax, %rax
	cmp	$4, %rcx
	jl	.Lp2_lrem
.Lp2_l4:
	vmovupd	(%r15,%rax,8), %ymm4
	vmovupd	(%rbx,%rax,8), %ymm5
	vfmadd132pd %ymm3, %ymm5, %ymm4
	vmovupd	%ymm4, (%rbx,%rax,8)
	add	$4, %rax
	cmp	%r11, %rax
	jl	.Lp2_l4
.Lp2_lrem:
	cmp	%rcx, %rax
	jge	.Lp2_ldone
.Lp2_l1:
	vmovsd	(%r15,%rax,8), %xmm4
	vmovsd	(%rbx,%rax,8), %xmm5
	vfmadd132sd %xmm0, %xmm5, %xmm4
	vmovsd	%xmm4, (%rbx,%rax,8)
	add	$1, %rax
	cmp	%rcx, %rax
	jl	.Lp2_l1
.Lp2_ldone:

	mov	-32(%rbp), %rax
	lea	(%r15,%rax,8), %r15	# next C row
	add	$1, %r10
	cmp	-16(%rbp), %r10
	jl	.Lp2_j

.Lp2_inext:
	add	$1, %r12
	cmp	-8(%rbp), %r12
	jl	.Lp2_i

.Ldone:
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
