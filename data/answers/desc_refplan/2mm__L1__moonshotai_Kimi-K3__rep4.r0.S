	.file	"mm2.S"
	.text
	.globl	mm2
	.type	mm2, @function
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# rdi = ni, rsi = nj, rdx = nk, rcx = nl
# xmm0 = alpha, xmm1 = beta
# r8 = tmp, r9 = A
# B, C, D on stack (at 8/16/24(%rsp) on entry; 56/64/72(%rsp) after pushes)
mm2:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	56(%rsp), %r10		# r10 = B
	mov	64(%rsp), %r11		# r11 = C
	mov	72(%rsp), %r12		# r12 = D

# ---------------------------------------------------------------------------
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   rbx = i, r13 = &tmp[i][0], r14 = &A[i][0], r9 = nj & -4
#   rbp = k, r15 = &B[k][0], rax = j
# ---------------------------------------------------------------------------
	mov	%rsi, %rax
	and	$-4, %rax		# cannot clobber r9 (A) before saving it
	mov	%r9, %r14		# r14 = &A[0][0]
	mov	%rax, %r9		# r9  = nj & -4
	mov	%r8, %r13		# r13 = &tmp[0][0]
	xor	%ebx, %ebx		# i = 0
	vxorpd	%ymm5, %ymm5, %ymm5	# zero for clearing tmp rows

.Lp1_i:
	# zero tmp row i (tmp may contain garbage)
	xor	%eax, %eax		# j = 0
.Lp1_zero_v:
	cmp	%r9, %rax
	jae	.Lp1_zero_s
	vmovupd	%ymm5, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lp1_zero_v
.Lp1_zero_s:
	cmp	%rsi, %rax
	jae	.Lp1_kinit
	vmovsd	%xmm5, (%r13,%rax,8)
	inc	%rax
	jmp	.Lp1_zero_s

.Lp1_kinit:
	xor	%ebp, %ebp		# k = 0
	mov	%r10, %r15		# r15 = &B[0][0]
.Lp1_k:
	# s = alpha * A[i][k], broadcast to all lanes of ymm2
	vmovsd	(%r14,%rbp,8), %xmm4
	vmulsd	%xmm4, %xmm0, %xmm4
	vbroadcastsd %xmm4, %ymm2
	xor	%eax, %eax		# j = 0
.Lp1_j_v:
	cmp	%r9, %rax
	jae	.Lp1_j_s
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r13,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lp1_j_v
.Lp1_j_s:
	cmp	%rsi, %rax
	jae	.Lp1_knext
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	inc	%rax
	jmp	.Lp1_j_s
.Lp1_knext:
	inc	%rbp
	lea	(%r15,%rsi,8), %r15	# next row of B (nj doubles)
	cmp	%rdx, %rbp
	jb	.Lp1_k

	inc	%rbx
	lea	(%r13,%rsi,8), %r13	# next row of tmp (nj doubles)
	lea	(%r14,%rdx,8), %r14	# next row of A (nk doubles)
	cmp	%rdi, %rbx
	jb	.Lp1_i

# ---------------------------------------------------------------------------
# Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#   rbx = i, r13 = &tmp[i][0], r14 = &D[i][0], r9 = nl & -4
#   rbp = j (summation index), r15 = &C[j][0], rax = l
#   ymm3 = beta in all lanes
# ---------------------------------------------------------------------------
	vbroadcastsd %xmm1, %ymm3
	mov	%rcx, %r9
	and	$-4, %r9		# r9 = nl & -4
	mov	%r8, %r13		# r13 = &tmp[0][0]
	mov	%r12, %r14		# r14 = &D[0][0]
	xor	%ebx, %ebx		# i = 0

.Lp2_i:
	# scale D row i by beta
	xor	%eax, %eax		# l = 0
.Lp2_scale_v:
	cmp	%r9, %rax
	jae	.Lp2_scale_s
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4, %rax
	jmp	.Lp2_scale_v
.Lp2_scale_s:
	cmp	%rcx, %rax
	jae	.Lp2_jinit
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lp2_scale_s

.Lp2_jinit:
	xor	%ebp, %ebp		# j = 0
	mov	%r11, %r15		# r15 = &C[0][0]
.Lp2_j:
	# broadcast tmp[i][j]
	vbroadcastsd (%r13,%rbp,8), %ymm2
	xor	%eax, %eax		# l = 0
.Lp2_l_v:
	cmp	%r9, %rax
	jae	.Lp2_l_s
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4, %rax
	jmp	.Lp2_l_v
.Lp2_l_s:
	cmp	%rcx, %rax
	jae	.Lp2_jnext
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lp2_l_s
.Lp2_jnext:
	inc	%rbp
	lea	(%r15,%rcx,8), %r15	# next row of C (nl doubles)
	cmp	%rsi, %rbp
	jb	.Lp2_j

	inc	%rbx
	lea	(%r13,%rsi,8), %r13	# next row of tmp (nj doubles)
	lea	(%r14,%rcx,8), %r14	# next row of D (nl doubles)
	cmp	%rdi, %rbx
	jb	.Lp2_i

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
