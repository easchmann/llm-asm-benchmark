# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes:  tmp = alpha * (A ni x nk  *  B nk x nj)
#            D    = beta * D + tmp * C   (C nj x nl, D ni x nl)
#
# tmp is used as scratch.  Step 1: for each row i of A, tmp row is zeroed,
# then for each k the scalar alpha*A[i][k] is broadcast and accumulated into
# the whole tmp row (tmp[j] += (alpha*A[i][k]) * B[k][j]).  Step 2: each row
# of D is scaled by beta, then for each j the scalar tmp[i][j] is broadcast
# and D[i][l] += tmp[i][j] * C[j][l] is accumulated.
#
# All inner loops are vectorized with AVX (4 doubles per iteration) with
# scalar/xmm tails, and are arranged so that per-element rounding matches
# the naive C loop exactly (no FMA needed).
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

	.text
	.globl mm2
	.type  mm2, @function
mm2:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$80, %rsp

	# ---- local stack frame (rsp-relative) ----
	#   0(%rsp): ni          8(%rsp): nj         16(%rsp): nk      24(%rsp): nl
	#  32(%rsp): A           40(%rsp): B         48(%rsp): C       56(%rsp): D
	#  64(%rsp): tmp base    72(%rsp): scratch (scaled A element)
	#  76(%rsp): scratch (beta scalar)
	# Stack arguments: 136(%rsp)=B, 144(%rsp)=C, 152(%rsp)=D

	mov	%rdi, 0(%rsp)		# ni
	mov	%rsi, 8(%rsp)		# nj
	mov	%rdx, 16(%rsp)		# nk
	mov	%rcx, 24(%rsp)		# nl
	mov	%r8, 64(%rsp)		# tmp
	mov	%r9, 32(%rsp)		# A
	mov	136(%rsp), %rax
	mov	%rax, 40(%rsp)		# B
	mov	144(%rsp), %rax
	mov	%rax, 48(%rsp)		# C
	mov	152(%rsp), %rax
	mov	%rax, 56(%rsp)		# D

	vmovddup	%xmm0, %xmm5		# xmm5 = alpha broadcast
	vmovddup	%xmm1, %xmm6		# xmm6 = beta  broadcast
	vmovsd		%xmm1, 76(%rsp)
	vbroadcastsd	76(%rsp), %ymm6		# ymm6 = beta broadcast
	vxorps		%ymm7, %ymm7, %ymm7	# ymm7 = 0.0 (for zeroing tmp)

# ================= Phase 1 : tmp = alpha * (A * B) =================
	mov	32(%rsp), %rbp		# rbp = A base (row ptr, advances nk*8 / i)
	mov	64(%rsp), %rbx		# rbx = tmp row ptr (advances nj*8 / i)
	mov	0(%rsp), %r12		# r12 = i counter (ni)
	mov	8(%rsp), %r13		# r13 = nj
	mov	40(%rsp), %r15		# r15 = B base
.Lp1_i:
	# --- zero tmp row: nj doubles ---
	mov	%r13, %rcx
	mov	%rbx, %rdx
.Lp1_z:
	cmp	$4, %rcx
	jb	.Lp1_zt
	vmovups		%ymm7, (%rdx)
	add	$32, %rdx
	sub	$4, %rcx
	jmp	.Lp1_z
.Lp1_zt:
	test	%rcx, %rcx
	jz	.Lp1_zd
	vmovsd		%xmm7, (%rdx)
	add	$8, %rdx
	dec	%rcx
	jmp	.Lp1_zt
.Lp1_zd:

	# --- k loop ---
	mov	16(%rsp), %r14		# r14 = k counter (nk)
	mov	%r15, %rsi		# rsi = B row ptr (advances nj*8 / k)
.Lp1_k:
	vmovsd		(%rbp), %xmm0		# a = A[i][k]
	add	$8, %rbp
	vmulsd		%xmm5, %xmm0, %xmm0	# a *= alpha
	vmovsd		%xmm0, 72(%rsp)
	vbroadcastsd	72(%rsp), %ymm1		# ymm1 = alpha * a  (all lanes)

	mov	%r13, %rcx
	mov	%rbx, %rdi
.Lp1_j:
	cmp	$4, %rcx
	jb	.Lp1_jt4
	vmovupd		(%rsi), %ymm2		# B[k][j..j+3]
	vmulpd			%ymm1, %ymm2, %ymm2	# (alpha*a) * b
	vaddpd			(%rdi), %ymm2, %ymm2	# tmp += ...
	vmovupd		%ymm2, (%rdi)
	add	$32, %rsi
	add	$32, %rdi
	sub	$4, %rcx
	jmp	.Lp1_j
.Lp1_jt4:
	test	$2, %rcx
	jz	.Lp1_jt1
	vmovupd		(%rsi), %xmm2
	vmulpd			%xmm1, %xmm2, %xmm2
	vaddpd			(%rdi), %xmm2, %xmm2
	vmovupd		%xmm2, (%rdi)
	add	$16, %rsi
	add	$16, %rdi
	sub	$2, %rcx
.Lp1_jt1:
	test	%rcx, %rcx
	jz	.Lp1_jd
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm1, %xmm2, %xmm2
	vaddsd		(%rdi), %xmm2, %xmm2
	vmovsd		%xmm2, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%rcx
	jmp	.Lp1_jt1
.Lp1_jd:
	dec	%r14
	jnz	.Lp1_k

	# advance tmp to next row (A row pointer already advanced nk*8)
	mov	%r13, %rax
	shl	$3, %rax
	add	%rax, %rbx
	dec	%r12
	jnz	.Lp1_i

# ================= Phase 2 : D = beta*D + tmp * C =================
	mov	0(%rsp), %r12		# r12 = i counter (ni)
	mov	56(%rsp), %rbp		# rbp = D row ptr (advances nl*8 / i)
	mov	48(%rsp), %r15		# r15 = C base
	mov	64(%rsp), %rbx		# rbx = tmp row ptr (advances nj*8 / i)
	mov	24(%rsp), %r13		# r13 = nl
.Lp2_i:
	# --- scale D row by beta ---
	mov	%r13, %rcx
	mov	%rbp, %rdx
.Lp2_ds:
	cmp	$4, %rcx
	jb	.Lp2_dst
	vmovupd		(%rdx), %ymm2
	vmulpd			%ymm6, %ymm2, %ymm2
	vmovupd		%ymm2, (%rdx)
	add	$32, %rdx
	sub	$4, %rcx
	jmp	.Lp2_ds
.Lp2_dst:
	test	$2, %rcx
	jz	.Lp2_dst1
	vmovupd		(%rdx), %xmm2
	vmulpd			%xmm6, %xmm2, %xmm2
	vmovupd		%xmm2, (%rdx)
	add	$16, %rdx
	sub	$2, %rcx
.Lp2_dst1:
	test	%rcx, %rcx
	jz	.Lp2_dsd
	vmovsd		(%rdx), %xmm2
	vmulsd		%xmm6, %xmm2, %xmm2
	vmovsd		%xmm2, (%rdx)
	add	$8, %rdx
	dec	%rcx
	jmp	.Lp2_dst1
.Lp2_dsd:

	# --- j loop over tmp row / C rows ---
	mov	8(%rsp), %r14		# r14 = j counter (nj)
	mov	%r15, %r10		# r10 = C row ptr (advances nl*8 / j)
.Lp2_j:
	vbroadcastsd	(%rbx), %ymm1		# ymm1 = tmp[i][j] (all lanes)
	mov	%r13, %rcx
	mov	%r10, %rsi
	mov	%rbp, %rdx
.Lp2_l:
	cmp	$4, %rcx
	jb	.Lp2_lt4
	vmovupd		(%rsi), %ymm2		# C[j][l..l+3]
	vmulpd			%ymm1, %ymm2, %ymm2	# t * c
	vaddpd			(%rdx), %ymm2, %ymm2	# + D (already beta-scaled)
	vmovupd		%ymm2, (%rdx)
	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rcx
	jmp	.Lp2_l
.Lp2_lt4:
	test	$2, %rcx
	jz	.Lp2_lt1
	vmovupd		(%rsi), %xmm2
	vmulpd			%xmm1, %xmm2, %xmm2
	vaddpd			(%rdx), %xmm2, %xmm2
	vmovupd		%xmm2, (%rdx)
	add	$16, %rsi
	add	$16, %rdx
	sub	$2, %rcx
.Lp2_lt1:
	test	%rcx, %rcx
	jz	.Lp2_ld
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm1, %xmm2, %xmm2
	vaddsd		(%rdx), %xmm2, %xmm2
	vmovsd		%xmm2, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rcx
	jmp	.Lp2_lt1
.Lp2_ld:
	add	$8, %rbx		# next tmp element
	mov	%r13, %rax
	shl	$3, %rax
	add	%rax, %r10		# next C row
	dec	%r14
	jnz	.Lp2_j

	mov	%r13, %rax
	shl	$3, %rax
	add	%rax, %rbp		# next D row (tmp row already advanced by j loop)
	dec	%r12
	jnz	.Lp2_i

	add	$80, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2
