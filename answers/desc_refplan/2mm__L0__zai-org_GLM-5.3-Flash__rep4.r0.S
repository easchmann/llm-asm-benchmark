# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# tmp = alpha * A * B ;  D = beta * D + tmp * C
#
# System V ABI, AT&T syntax, AVX (256-bit) only.

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	# stack args now: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
	mov	56(%rsp), %r10		# B
	mov	64(%rsp), %r11		# C
	mov	72(%rsp), %r12		# D
	push	%rdi			# save ni (phase 2 needs it again)
	push	%rcx			# save nl

	# xmm0 = [alpha, alpha], ymm0 = alpha broadcast
	vpermilpd	$0, %xmm0, %xmm0
	vpbroadcastq	%xmm0, %ymm0
	# ymm3 = beta broadcast (low lane of xmm3 also = beta)
	vpermilpd	$0, %xmm1, %xmm1
	vpbroadcastq	%xmm1, %ymm3

# ------------------------------------------------------------------
# Phase 1: tmp[i][j] += alpha * A[i][k] * B[k][j]
#
#   rbx : i loop count (ni)
#   r13 : row i of tmp           (+8*nj per i)
#   r14 : row i of A             (+8*nk per i)
#   rbp : k loop counter
#   r15 : row k of B             (+8*nj per k, reset per i; base in r10)
#   rax : j loop counter
#   r9  : nj & -4 (vector limit)
#   rsi : nj (scalar limit)         (unchanged)
#   rdx : nk (k limit)              (unchanged)
#   rcx : 8*nj (byte stride)        (nl was saved on the stack)
# ------------------------------------------------------------------
	mov	%rdi, %rbx		# ni
	mov	%r8, %r13		# tmp row pointer
	mov	%r9, %r14		# A row pointer
.Lp1i:
	test	%rbx, %rbx
	je	.Lp2
	mov	%r10, %r15		# B row pointer restarts at B
	mov	%rsi, %rcx
	shl	$3, %rcx		# rcx = 8*nj (byte stride of tmp/B rows)

	# zero row i of tmp (its initial contents are undefined)
	mov	%rsi, %r9
	and	$-4, %r9		# r9 = nj & -4
	xor	%rax, %rax
	vxorpd	%ymm4, %ymm4, %ymm4
.Lp1zv:
	cmp	%r9, %rax
	jae	.Lp1zs
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1zv
.Lp1zs:
	cmp	%rsi, %rax
	jae	.Lp1zd
	vmovsd	%xmm4, (%r13,%rax,8)
	inc	%rax
	jmp	.Lp1zs
.Lp1zd:
	xor	%ebp, %ebp		# k = 0
.Lp1k:
	cmp	%rdx, %rbp		# k < nk ?
	jae	.Lp1ke
	# s = alpha * A[i][k], broadcast to all lanes
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2
	# vector part: j in [0, nj & -4)
	xor	%rax, %rax
.Lp1jv:
	cmp	%r9, %rax
	jae	.Lp1js
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r13,%rax,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1jv
.Lp1js:
	# scalar tail: j in [nj & -4, nj)
	cmp	%rsi, %rax
	jae	.Lp1jd
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r13,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	inc	%rax
	jmp	.Lp1js
.Lp1jd:
	inc	%rbp
	add	%rcx, %r15		# next row of B (+8*nj)
	jmp	.Lp1k
.Lp1ke:
	add	%rcx, %r13		# next row of tmp (+8*nj)
	mov	%rdx, %rax
	shl	$3, %rax
	add	%rax, %r14		# next row of A (+8*nk)
	dec	%rbx
	jmp	.Lp1i

# ------------------------------------------------------------------
# Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
#
#   rbx : i loop count (ni)
#   r13 : row i of tmp          (+8*nj per i)
#   r14 : row i of D            (+8*nl per i)
#   rbp : j loop counter over tmp's columns / C's rows
#   r15 : row j of C            (+8*nl per j, reset per i; base in r11)
#   rax : l loop counter
#   r9  : nl & -4 (vector limit)
#   rdx : nl (scalar limit)        (nk no longer needed)
#   r12 : 8*nl (byte stride of C/D rows)   (D base already in r14)
#   rsi : nj (limit of j loop)     (unchanged)
#   rcx : scratch for 8*nj
# ------------------------------------------------------------------
.Lp2:
	mov	8(%rsp), %rbx		# reload ni
	mov	(%rsp), %rdx		# reload nl
	mov	%r8, %r13		# tmp row pointer
	mov	%r12, %r14		# D row pointer
	mov	%r11, %r15		# C row pointer
	mov	%rdx, %r9
	and	$-4, %r9		# r9 = nl & -4
	mov	%rdx, %r12
	shl	$3, %r12		# r12 = 8*nl (C/D row byte stride)
.Lp2i:
	test	%rbx, %rbx
	je	.Ldone
	# scale row i of D by beta (vector part)
	xor	%rax, %rax
.Lp2sv:
	cmp	%r9, %rax
	jae	.Lp2ss
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2sv
.Lp2ss:
	# scalar tail of beta scaling
	cmp	%rdx, %rax
	jae	.Lp2sd
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lp2ss
.Lp2sd:
	xor	%ebp, %ebp		# j = 0
.Lp2j:
	cmp	%rsi, %rbp		# j < nj ?
	jae	.Lp2je
	# broadcast tmp[i][j]
	vbroadcastsd	(%r13,%rbp,8), %ymm2
	# vector part: l in [0, nl & -4)
	xor	%rax, %rax
.Lp2lv:
	cmp	%r9, %rax
	jae	.Lp2ls
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r14,%rax,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2lv
.Lp2ls:
	# scalar tail: l in [nl & -4, nl)
	cmp	%rdx, %rax
	jae	.Lp2ld
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r14,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lp2ls
.Lp2ld:
	inc	%rbp
	add	%r12, %r15		# next row of C (+8*nl)
	jmp	.Lp2j
.Lp2je:
	mov	%rsi, %rcx
	shl	$3, %rcx
	add	%rcx, %r13		# next row of tmp (+8*nj)
	add	%r12, %r14		# next row of D (+8*nl)
	mov	%r11, %r15		# C row pointer restarts at C
	dec	%rbx
	jmp	.Lp2i

.Ldone:
	vzeroupper
	pop	%rcx
	pop	%rdi
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2
