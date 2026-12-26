# mm2(long ni, long nj, long nk, long nl,
#     double alpha, double beta,
#     double *tmp, const double *A, const double *B,
#     const double *C, double *D)
#
# Phase 1: tmp[i,j] = sum_k alpha*A[i,k]*B[k,j]     (tmp is ni x nj)
# Phase 2: D[i,j]   = beta*D[i,j] + sum_k tmp[i,k]*C[k,j]  (D is ni x nl)
#
# System V AMD64 ABI, GNU as, AT&T syntax. AVX2 (256-bit, no FMA so that
# the rounding exactly matches the scalar reference).
#
# Entry: ni=%rdi nj=%rsi nk=%rdx nl=%rcx alpha=%xmm0 beta=%xmm1
#        tmp=%r8 A=%r9   B=8(%rsp) C=16(%rsp) D=24(%rsp)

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
	# after the 6 pushes: B=56(%rsp) C=64(%rsp) D=72(%rsp)

	mov	%rdi, %rbx		# rbx = ni
	mov	%rsi, %rbp		# rbp = nj
	mov	%rdx, %r12		# r12 = nk        (phase 1)
	mov	%rcx, %r13		# r13 = nl
	mov	%r8,  %r14		# r14 = tmp base  (never modified)
	mov	%r9,  %r15		# r15 = A row ptr (phase 1)

	vbroadcastsd %xmm0, %ymm12	# ymm12 = alpha in all 4 lanes
	vbroadcastsd %xmm1, %ymm13	# ymm13 = beta  in all 4 lanes

	lea	(,%rbp,8), %r11		# r11 = 8*nj (B / tmp row stride, bytes)
	mov	56(%rsp), %r10		# r10 = B base
	mov	%rbx, %r8		# r8  = row counter (ni ... 1)
	mov	%r14, %r9		# r9  = tmp row ptr

# ---------------------------------------------------------------------------
# Phase 1:  tmp = alpha * A * B
# ---------------------------------------------------------------------------
	.p2align 4
.Lp1_rows:
	xor	%ecx, %ecx		# j = 0
	mov	%rbp, %rdi
	and	$-8, %rdi		# bound8 = nj & ~7
	cmp	%rdi, %rcx
	jge	.Lp1_t4

	# ---- 8 columns at a time (two 4-wide accumulators) ----
	.p2align 4
.Lp1_v8:
	mov	%r15, %rax		# walk A[i,0..nk)
	mov	%r10, %rdx		# walk B[0,..] rows
	mov	%r12, %rsi		# k = nk
	vxorpd	%ymm15, %ymm15, %ymm15
	vxorpd	%ymm9,  %ymm9,  %ymm9
	.p2align 4
.Lp1_k8:
	vbroadcastsd (%rax), %ymm14	# A[i,k]
	vmulpd	%ymm12, %ymm14, %ymm14	# alpha * A[i,k]
	vmovupd	(%rdx,%rcx,8), %ymm0	# B[k, j..j+3]
	vmovupd	32(%rdx,%rcx,8), %ymm1	# B[k, j+4..j+7]
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm15, %ymm15
	vaddpd	%ymm1,  %ymm9,  %ymm9
	add	$8, %rax
	add	%r11, %rdx		# next B row (8*nj bytes)
	dec	%rsi
	jnz	.Lp1_k8
	vmovupd	%ymm15, (%r9,%rcx,8)
	vmovupd	%ymm9, 32(%r9,%rcx,8)
	add	$8, %rcx
	cmp	%rdi, %rcx
	jl	.Lp1_v8

	# ---- one optional 4-column block ----
.Lp1_t4:
	mov	%rbp, %rdi
	and	$-4, %rdi		# bound4 = nj & ~3
	cmp	%rdi, %rcx
	jge	.Lp1_ts
	mov	%r15, %rax
	mov	%r10, %rdx
	mov	%r12, %rsi
	vxorpd	%ymm15, %ymm15, %ymm15
	.p2align 4
.Lp1_k4:
	vbroadcastsd (%rax), %ymm14
	vmulpd	%ymm12, %ymm14, %ymm14
	vmovupd	(%rdx,%rcx,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm15, %ymm15
	add	$8, %rax
	add	%r11, %rdx
	dec	%rsi
	jnz	.Lp1_k4
	vmovupd	%ymm15, (%r9,%rcx,8)
	add	$4, %rcx

	# ---- scalar remainder (0..3 columns) ----
.Lp1_ts:
	cmp	%rbp, %rcx
	jge	.Lp1_rowdone
	.p2align 4
.Lp1_s:
	mov	%r15, %rax
	mov	%r10, %rdx
	mov	%r12, %rsi
	vxorpd	%xmm15, %xmm15, %xmm15
	.p2align 4
.Lp1_ks:
	vmovsd	(%rax), %xmm14		# A[i,k]
	vmulsd	%xmm12, %xmm14, %xmm14	# alpha * A[i,k]
	vmovsd	(%rdx,%rcx,8), %xmm0	# B[k,j]
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm15, %xmm15
	add	$8, %rax
	add	%r11, %rdx
	dec	%rsi
	jnz	.Lp1_ks
	vmovsd	%xmm15, (%r9,%rcx,8)
	inc	%rcx
	cmp	%rbp, %rcx
	jl	.Lp1_s

.Lp1_rowdone:
	add	%r11, %r9		# tmp row += 8*nj
	lea	(%r15,%r12,8), %r15	# A row   += 8*nk
	dec	%r8
	jnz	.Lp1_rows

# ---------------------------------------------------------------------------
# Phase 2:  D = beta*D + tmp * C
# ---------------------------------------------------------------------------
	mov	64(%rsp), %r10		# r10 = C base
	mov	%r11, %r12		# r12 = 8*nj (tmp row stride)  [do first]
	lea	(,%r13,8), %r11		# r11 = 8*nl (C / D row stride)
	mov	72(%rsp), %r15		# r15 = D row ptr
	mov	%rbx, %r8		# r8  = row counter (ni ... 1)
	mov	%r14, %r9		# r9  = tmp row ptr

	.p2align 4
.Lp2_rows:
	xor	%ecx, %ecx		# j = 0
	mov	%r13, %rdi
	and	$-8, %rdi		# bound8 = nl & ~7
	cmp	%rdi, %rcx
	jge	.Lp2_t4

	# ---- 8 columns at a time ----
	.p2align 4
.Lp2_v8:
	mov	%r9, %rax		# walk tmp[i,0..nj)
	mov	%r10, %rdx		# walk C[0,..] rows
	mov	%rbp, %rsi		# k = nj
	vmovupd	(%r15,%rcx,8), %ymm15	# D[i, j..j+3]
	vmovupd	32(%r15,%rcx,8), %ymm9	# D[i, j+4..j+7]
	vmulpd	%ymm13, %ymm15, %ymm15	# D *= beta
	vmulpd	%ymm13, %ymm9,  %ymm9
	.p2align 4
.Lp2_k8:
	vbroadcastsd (%rax), %ymm14	# tmp[i,k]
	vmovupd	(%rdx,%rcx,8), %ymm0	# C[k, j..j+3]
	vmovupd	32(%rdx,%rcx,8), %ymm1	# C[k, j+4..j+7]
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm15, %ymm15
	vaddpd	%ymm1,  %ymm9,  %ymm9
	add	$8, %rax
	add	%r11, %rdx		# next C row (8*nl bytes)
	dec	%rsi
	jnz	.Lp2_k8
	vmovupd	%ymm15, (%r15,%rcx,8)
	vmovupd	%ymm9, 32(%r15,%rcx,8)
	add	$8, %rcx
	cmp	%rdi, %rcx
	jl	.Lp2_v8

	# ---- one optional 4-column block ----
.Lp2_t4:
	mov	%r13, %rdi
	and	$-4, %rdi		# bound4 = nl & ~3
	cmp	%rdi, %rcx
	jge	.Lp2_ts
	mov	%r9, %rax
	mov	%r10, %rdx
	mov	%rbp, %rsi
	vmovupd	(%r15,%rcx,8), %ymm15
	vmulpd	%ymm13, %ymm15, %ymm15	# D *= beta
	.p2align 4
.Lp2_k4:
	vbroadcastsd (%rax), %ymm14
	vmovupd	(%rdx,%rcx,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm15, %ymm15
	add	$8, %rax
	add	%r11, %rdx
	dec	%rsi
	jnz	.Lp2_k4
	vmovupd	%ymm15, (%r15,%rcx,8)
	add	$4, %rcx

	# ---- scalar remainder (0..3 columns) ----
.Lp2_ts:
	cmp	%r13, %rcx
	jge	.Lp2_rowdone
	.p2align 4
.Lp2_s:
	mov	%r9, %rax
	mov	%r10, %rdx
	mov	%rbp, %rsi
	vmovsd	(%r15,%rcx,8), %xmm15	# D[i,j]
	vmulsd	%xmm13, %xmm15, %xmm15	# D[i,j] *= beta
	.p2align 4
.Lp2_ks:
	vmovsd	(%rax), %xmm14		# tmp[i,k]
	vmovsd	(%rdx,%rcx,8), %xmm0	# C[k,j]
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm15, %xmm15
	add	$8, %rax
	add	%r11, %rdx
	dec	%rsi
	jnz	.Lp2_ks
	vmovsd	%xmm15, (%r15,%rcx,8)
	inc	%rcx
	cmp	%r13, %rcx
	jl	.Lp2_s

.Lp2_rowdone:
	add	%r12, %r9		# tmp row += 8*nj
	add	%r11, %r15		# D row   += 8*nl
	dec	%r8
	jnz	.Lp2_rows

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
