	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# rdi=ni  rsi=nj  rdx=nk  rcx=nl
# xmm0=alpha  xmm1=beta
# r8=tmp  r9=A  [rbp+16]=B  [rbp+24]=C  [rbp+32]=D
#
# Locals live in the area allocated by "sub $128,%rsp", addressed via %rsp,
# which is BELOW the pushed callee-saved registers.
#   0(%rsp)  ni
#   8(%rsp)  nj
#  16(%rsp)  nk
#  24(%rsp)  nl
#  32(%rsp)  tmp
#  40(%rsp)  A
#  48(%rsp)  B
#  56(%rsp)  C
#  64(%rsp)  D
#  72(%rsp)  alpha
#  80(%rsp)  beta

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$128, %rsp

	# stash parameters in the local frame (below saved registers)
	mov	%rdi, 0(%rsp)		# ni
	mov	%rsi, 8(%rsp)		# nj
	mov	%rdx, 16(%rsp)		# nk
	mov	%rcx, 24(%rsp)		# nl
	mov	%r8,  32(%rsp)		# tmp
	mov	%r9,  40(%rsp)		# A
	mov	16(%rbp), %rax
	mov	%rax, 48(%rsp)		# B
	mov	24(%rbp), %rax
	mov	%rax, 56(%rsp)		# C
	mov	32(%rbp), %rax
	mov	%rax, 64(%rsp)		# D
	vmovsd	%xmm0, 72(%rsp)		# alpha
	vmovsd	%xmm1, 80(%rsp)		# beta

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
	mov	32(%rsp), %r13
	mov	%r12, %rax
	imul	8(%rsp), %rax
	lea	(%r13,%rax,8), %r13	# r13 = &tmp[i][0]

	# zero tmp row
	mov	8(%rsp), %rcx		# nj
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
	mov	40(%rsp), %r14
	mov	%r12, %rax
	imul	16(%rsp), %rax		# i*nk
	lea	(%r14,%rax,8), %r14

	mov	48(%rsp), %r15		# r15 = &B[0][0]  (advances by nj each k)
	xor	%r10, %r10		# k = 0
.Lp1_k:
	# s = alpha * A[i][k]
	vmovsd	(%r14,%r10,8), %xmm0
	vmulsd	72(%rsp), %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm3

	mov	8(%rsp), %rcx		# nj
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

	mov	8(%rsp), %rax
	lea	(%r15,%rax,8), %r15	# B row advance
	add	$1, %r10
	cmp	16(%rsp), %r10
	jl	.Lp1_k

	add	$1, %r12
	cmp	0(%rsp), %r12
	jl	.Lp1_i
	jmp	.Lphase2_prep

#######################################################################
# nk <= 0 : tmp = 0 (so contribution is zero); still need D scaling
#######################################################################
.Lzero_tmp_only:
	mov	32(%rsp), %r13
	mov	0(%rsp), %rax
	imul	8(%rsp), %rax		# ni*nj elements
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
	mov	24(%rsp), %rax		# nl
	test	%rax, %rax
	jle	.Ldone

	vbroadcastsd 80(%rsp), %ymm6	# beta in all lanes
	vmovsd	80(%rsp), %xmm7		# beta scalar

	xor	%r12, %r12		# i = 0
.Lp2_i:
	# D row: rbx = &D[i][0]
	mov	64(%rsp), %rbx
	mov	%r12, %rax
	imul	24(%rsp), %rax
	lea	(%rbx,%rax,8), %rbx

	# D row *= beta
	mov	24(%rsp), %rcx		# nl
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

	mov	8(%rsp), %rax		# nj
	test	%rax, %rax
	jle	.Lp2_inext

	# tmp row base: r13 = &tmp[i][0]
	mov	32(%rsp), %r13
	mov	%r12, %rax
	imul	8(%rsp), %rax
	lea	(%r13,%rax,8), %r13

	mov	56(%rsp), %r15		# &C[0][0]
	xor	%r10, %r10		# j = 0
.Lp2_j:
	vmovsd	(%r13,%r10,8), %xmm0	# t = tmp[i][j]
	vbroadcastsd %xmm0, %ymm3

	mov	24(%rsp), %rcx		# nl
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

	mov	24(%rsp), %rax
	lea	(%r15,%rax,8), %r15	# next C row
	add	$1, %r10
	cmp	8(%rsp), %r10
	jl	.Lp2_j

.Lp2_inext:
	add	$1, %r12
	cmp	0(%rsp), %r12
	jl	.Lp2_i

.Ldone:
	vzeroupper
	add	$128, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
