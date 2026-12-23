# mm2 — D = beta*D + (alpha * A*B) * C
#   tmp (ni x nj) holds alpha * A*B between the two passes.
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (no AVX-512, no FMA).

	.text
	.globl mm2
	.type mm2, @function
mm2:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp

	# stack args after 6 pushes: B=56(%rsp), C=64(%rsp), D=72(%rsp)
	mov	56(%rsp), %rbx		# rbx = B  (pass 1)
	mov	64(%rsp), %rbp		# rbp = C
	mov	72(%rsp), %r12		# r12 = D
	mov	%r8,  %r11		# r11 = tmp base
	mov	%r9,  %r14		# r14 = A

	vbroadcastsd %xmm0, %ymm14	# ymm14 = alpha broadcast
	vbroadcastsd %xmm1, %ymm13	# ymm13 = beta broadcast

	# r9 = 8*(nj & ~3) : pass-1 vector column byte limit
	# (also the safe bound for the 32-byte zero-init stores)
	mov	%rsi, %r9
	and	$-4, %r9
	shl	$3, %r9

	# rax = 8*nk : pass-1 k-loop byte limit
	mov	%rdx, %rax
	shl	$3, %rax

	vxorps	%ymm5, %ymm5, %ymm5	# zero constant

	mov	%rdi, %rdx		# pass-1 i counter = ni
	mov	%r11, %r15		# r15 = current tmp row

# ---------------- PASS 1 : tmp = alpha * A*B ----------------
.Lp1_i:
	# zero-init tmp row: vector body covers the 4-wide columns only
	# (must not store full ymm chunks past the array when nj & 3 != 0)
	xor	%r8, %r8
.Lp1_zero:
	cmp	%r9, %r8
	jae	.Lp1_ztail
	vmovupd	%ymm5, (%r15,%r8)
	add	$32, %r8
	jmp	.Lp1_zero
.Lp1_ztail:
	test	$2, %rsi		# (nj&3) >= 2 ?
	jz	.Lp1_z1
	movsd	%xmm5, (%r15,%r8)
	movhpd	%xmm5, 8(%r15,%r8)
	add	$16, %r8
.Lp1_z1:
	test	$1, %rsi		# (nj&3) odd ?
	jz	.Lp1_zdone
	movsd	%xmm5, (%r15,%r8)
.Lp1_zdone:

	mov	%rbx, %r10		# r10 = B row base
	xor	%r13, %r13		# r13 = k byte offset
.Lp1_k:
	cmp	%rax, %r13
	jae	.Lp1_kdone
	vbroadcastsd (%r14,%r13), %ymm3	# ymm3 = A[i][k]
	vmulpd	%ymm14, %ymm3, %ymm3	# fold alpha

	xor	%r8, %r8		# r8 = j byte offset
.Lp1_j:
	cmp	%r9, %r8
	jae	.Lp1_jt
	vmovupd	(%r10,%r8), %ymm4	# B chunk
	vmulpd	%ymm3, %ymm4, %ymm4	# * alpha*A
	vmovupd	(%r15,%r8), %ymm6	# tmp chunk
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%r15,%r8)
	add	$32, %r8
	jmp	.Lp1_j
.Lp1_jt:
	# 2-wide tail
	test	$2, %rsi
	jz	.Lp1_j1
	vmovddup (%r14,%r13), %xmm3	# A[i][k] -> both lanes
	vmulpd	%xmm14, %xmm3, %xmm3	# fold alpha
	movsd	(%r10,%r8), %xmm6	# B pair
	movhpd	8(%r10,%r8), %xmm6
	vmulpd	%xmm3, %xmm6, %xmm6
	movsd	(%r15,%r8), %xmm7	# tmp pair
	movhpd	8(%r15,%r8), %xmm7
	vaddpd	%xmm6, %xmm7, %xmm7
	movsd	%xmm7, (%r15,%r8)
	movhpd	%xmm7, 8(%r15,%r8)
	add	$16, %r8
.Lp1_j1:
	# 1-wide tail
	test	$1, %rsi
	jz	.Lp1_jd
	movsd	(%r14,%r13), %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3	# alpha*A
	movsd	(%r10,%r8), %xmm6	# B
	vmulsd	%xmm3, %xmm6, %xmm6
	movsd	(%r15,%r8), %xmm7	# tmp
	vaddsd	%xmm6, %xmm7, %xmm7
	movsd	%xmm7, (%r15,%r8)
	add	$8, %r8
.Lp1_jd:
	lea	(%r10,%rsi,8), %r10	# next B row
	add	$8, %r13
	jmp	.Lp1_k
.Lp1_kdone:
	lea	(%r14,%rax), %r14	# next A row (stride 8*nk)
	lea	(%r15,%rsi,8), %r15	# next tmp row (stride 8*nj)
	dec	%rdx
	jnz	.Lp1_i

# ---------------- PASS 2 : D = beta*D + tmp*C ----------------
	mov	%rsi, %rbx
	shl	$3, %rbx		# rbx = 8*nj : pass-2 k-loop byte limit
	mov	%rcx, %rax
	and	$-4, %rax
	shl	$3, %rax		# rax = 8*(nl & ~3) : vector column byte limit
	mov	%r11, %r15		# r15 = current tmp row
	mov	%r12, %r8		# r8  = current D row
	mov	%rdi, %r12		# pass-2 i counter = ni

.Lp2_i:
	xor	%r9, %r9		# r9 = column byte offset
.Lp2_j:
	cmp	%rax, %r9
	jae	.Lp2_jt
	vmovupd	(%r8,%r9), %ymm4	# D chunk
	vmulpd	%ymm13, %ymm4, %ymm2	# ymm2 = beta*D
	xor	%r13, %r13
	mov	%rbp, %r10		# r10 = C row base (reset per chunk)
.Lp2_k:
	cmp	%rbx, %r13
	jae	.Lp2_kd
	vbroadcastsd (%r15,%r13), %ymm3	# tmp[i][k]
	vmovupd	(%r10,%r9), %ymm4	# C chunk
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	add	$8, %r13
	lea	(%r10,%rcx,8), %r10	# next C row
	jmp	.Lp2_k
.Lp2_kd:
	vmovupd	%ymm2, (%r8,%r9)
	add	$32, %r9
	jmp	.Lp2_j
.Lp2_jt:
	# 2-wide tail
	test	$2, %rcx
	jz	.Lp2_j1
	movsd	(%r8,%r9), %xmm2	# D pair
	movhpd	8(%r8,%r9), %xmm2
	vmulpd	%xmm13, %xmm2, %xmm2	# beta*D
	xor	%r13, %r13
	mov	%rbp, %r10
.Lp2_k2:
	cmp	%rbx, %r13
	jae	.Lp2_k2d
	vmovddup (%r15,%r13), %xmm3	# tmp[i][k]
	movsd	(%r10,%r9), %xmm4	# C pair
	movhpd	8(%r10,%r9), %xmm4
	vmulpd	%xmm3, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	add	$8, %r13
	lea	(%r10,%rcx,8), %r10
	jmp	.Lp2_k2
.Lp2_k2d:
	movsd	%xmm2, (%r8,%r9)
	movhpd	%xmm2, 8(%r8,%r9)
	add	$16, %r9
.Lp2_j1:
	# 1-wide tail
	test	$1, %rcx
	jz	.Lp2_jd
	movsd	(%r8,%r9), %xmm2	# D elem
	vmulsd	%xmm13, %xmm2, %xmm2	# beta*D
	xor	%r13, %r13
	mov	%rbp, %r10
.Lp2_k3:
	cmp	%rbx, %r13
	jae	.Lp2_k3d
	movsd	(%r15,%r13), %xmm3	# tmp[i][k]
	movsd	(%r10,%r9), %xmm4	# C elem
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	add	$8, %r13
	lea	(%r10,%rcx,8), %r10
	jmp	.Lp2_k3
.Lp2_k3d:
	movsd	%xmm2, (%r8,%r9)
	add	$8, %r9
.Lp2_jd:
	lea	(%r8,%rcx,8), %r8	# next D row (stride 8*nl)
	lea	(%r15,%rsi,8), %r15	# next tmp row (stride 8*nj)
	dec	%r12
	jnz	.Lp2_i

	vzeroupper
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size mm2, .-mm2
