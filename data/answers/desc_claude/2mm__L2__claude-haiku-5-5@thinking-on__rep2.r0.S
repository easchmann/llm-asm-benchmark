	.file	"mm2.S"
	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#                r8=tmp, r9=A
# Stack args (at entry): 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
#
# Phase 1: tmp = 0; for i,k: t = alpha*A[i][k]; for j: tmp[i][j] += t*B[k][j]
# Phase 2: D *= beta;  for i,j: t = tmp[i][j]; for l: D[i][l] += t*C[j][l]

mm2:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$40, %rsp

	# local frame:
	#   0(%rsp)  alpha
	#   8(%rsp)  beta
	#  16(%rsp)  B
	#  24(%rsp)  C
	#  32(%rsp)  D
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)

	mov	%rdi, %rbx		# rbx = ni
	mov	%rsi, %r12		# r12 = nj
	mov	%rdx, %r13		# r13 = nk
	mov	%rcx, %r14		# r14 = nl
	mov	%r8,  %r15		# r15 = tmp
	mov	%r9,  %rbp		# rbp = A

	mov	96(%rsp), %rax		# B  (entry 8 + 6 pushes*8 + 40)
	mov	%rax, 16(%rsp)
	mov	104(%rsp), %rax		# C
	mov	%rax, 24(%rsp)
	mov	112(%rsp), %rax		# D
	mov	%rax, 32(%rsp)

	# ---- zero tmp (ni*nj elements) ----
	mov	%rbx, %rax
	imul	%r12, %rax		# rax = ni*nj
	xor	%r8, %r8
.Lzero_loop:
	cmp	%rax, %r8
	jge	.Lzero_done
	movq	$0, (%r15,%r8,8)
	inc	%r8
	jmp	.Lzero_loop
.Lzero_done:

	# ---- Phase 1: tmp += alpha * A * B ----
	xor	%r8, %r8		# i
.Lp1_i:
	cmp	%rbx, %r8
	jge	.Lp1_done
	xor	%r9, %r9		# k
.Lp1_k:
	cmp	%r13, %r9
	jge	.Lp1_k_done

	# xmm0 = broadcast(alpha * A[i*nk + k])
	mov	%r8, %rax
	imul	%r13, %rax
	add	%r9, %rax
	movsd	(%rbp,%rax,8), %xmm0
	mulsd	0(%rsp), %xmm0
	unpcklpd	%xmm0, %xmm0

	# rdi = &tmp[i][0]
	mov	%r8, %rax
	imul	%r12, %rax
	lea	(%r15,%rax,8), %rdi

	# rsi = &B[k][0]
	mov	16(%rsp), %rsi
	mov	%r9, %rax
	imul	%r12, %rax
	lea	(%rsi,%rax,8), %rsi

	xor	%r10, %r10		# j
.Lp1_j_pk:
	lea	2(%r10), %rax
	cmp	%r12, %rax
	jg	.Lp1_j_tail
	movupd	(%rsi,%r10,8), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	(%rdi,%r10,8), %xmm2
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rdi,%r10,8)
	add	$2, %r10
	jmp	.Lp1_j_pk
.Lp1_j_tail:
	cmp	%r12, %r10
	jge	.Lp1_k_next
	movsd	(%rsi,%r10,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdi,%r10,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdi,%r10,8)
	inc	%r10
	jmp	.Lp1_j_tail

.Lp1_k_next:
	inc	%r9
	jmp	.Lp1_k
.Lp1_k_done:
	inc	%r8
	jmp	.Lp1_i
.Lp1_done:

	# ---- Scale D by beta (ni*nl elements) ----
	movsd	8(%rsp), %xmm0
	mov	%rbx, %rax
	imul	%r14, %rax		# rax = ni*nl
	mov	32(%rsp), %rdi		# D
	xor	%r8, %r8
.Lscale_loop:
	cmp	%rax, %r8
	jge	.Lscale_done
	movsd	(%rdi,%r8,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdi,%r8,8)
	inc	%r8
	jmp	.Lscale_loop
.Lscale_done:

	# ---- Phase 2: D += tmp * C ----
	xor	%r8, %r8		# i
.Lp2_i:
	cmp	%rbx, %r8
	jge	.Lp2_done
	xor	%r9, %r9		# j
.Lp2_j:
	cmp	%r12, %r9
	jge	.Lp2_j_done

	# xmm0 = broadcast(tmp[i][j])
	mov	%r8, %rax
	imul	%r12, %rax
	add	%r9, %rax
	movsd	(%r15,%rax,8), %xmm0
	unpcklpd	%xmm0, %xmm0

	# rdi = &D[i][0]
	mov	%r8, %rax
	imul	%r14, %rax
	mov	32(%rsp), %rdi
	lea	(%rdi,%rax,8), %rdi

	# rsi = &C[j][0]
	mov	24(%rsp), %rsi
	mov	%r9, %rax
	imul	%r14, %rax
	lea	(%rsi,%rax,8), %rsi

	xor	%r10, %r10		# l
.Lp2_l_pk:
	lea	2(%r10), %rax
	cmp	%r14, %rax
	jg	.Lp2_l_tail
	movupd	(%rsi,%r10,8), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	(%rdi,%r10,8), %xmm2
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rdi,%r10,8)
	add	$2, %r10
	jmp	.Lp2_l_pk
.Lp2_l_tail:
	cmp	%r14, %r10
	jge	.Lp2_j_next
	movsd	(%rsi,%r10,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdi,%r10,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdi,%r10,8)
	inc	%r10
	jmp	.Lp2_l_tail

.Lp2_j_next:
	inc	%r9
	jmp	.Lp2_j
.Lp2_j_done:
	inc	%r8
	jmp	.Lp2_i
.Lp2_done:

	add	$40, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
