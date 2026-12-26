	.file	"gemm.s"
	.text
	.globl	gemm
	.type	gemm, @function

# ---------------------------------------------------------------------------
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major, C updated in
# place.  For every (i,j):
#
#     C[i][j] = beta*C[i][j] + sum_k ( (alpha*A[i][k]) * B[k][j] )
#
# The per element sequence of double precision operations is exactly the one
# of the reference loop: the beta scaling is applied first and exactly once,
# then one term per k in increasing k, each computed as (alpha*A[i][k]) first,
# then multiplied by B[k][j], then added to C[i][j] -- so no FMA is used and
# no rounding step is merged or reordered.  Registers/addresses used are
# always inside the given arrays; no other function is called; only SSE2, AVX
# and AVX2 instructions are used (no AVX-512).
# ---------------------------------------------------------------------------

gemm:
	# ---------------- prologue ----------------
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp		# 16-byte aligned rsp, 4 slots

	#  stack slots:
	#    0(%rsp)  nk
	#    8(%rsp)  C pointer of the current 4-row block
	#   16(%rsp)  A pointer of the current 4-row block
	#   24(%rsp)  row-driver continuation flag
	#             0 -> go back to the 4-row block loop, 1 -> finished
	#
	#  long lived registers:
	#   r12 = nj*8  (row stride of B and C, bytes)
	#   r13 = nk*8  (row stride of A, bytes)
	#   rbp = B base pointer (constant)
	#   rbx = number of rows still to process
	#   xmm12 = alpha, ymm13 = beta in all lanes (xmm13[63:0] = beta)

	movq	%rdx, 0(%rsp)		# nk
	movq	%rsi, %r12
	shlq	$3, %r12		# nj*8
	movq	%rdx, %r13
	shlq	$3, %r13		# nk*8
	movq	%rcx, 8(%rsp)		# C
	movq	%r8, 16(%rsp)		# A
	movq	%r9, %rbp		# B
	movq	%rdi, %rbx		# ni  (rows left)
	movq	$0, 24(%rsp)
	vmovapd	%xmm0, %xmm12		# alpha
	vbroadcastsd %xmm1, %ymm13	# beta

# ================= main loop: 4 rows at a time =================
.Lrows:
	cmpq	$4, %rbx
	jb	.Ltail

	movq	16(%rsp), %r14		# A[i][0] of the block
	movq	8(%rsp), %rdi		# C[i][0] of the block, first chunk
	movq	%rbp, %rsi		# B[0][0],                   first chunk

.Lk48_head:
	movq	8(%rsp), %rdx
	movq	%r12, %rax
	andq	$-64, %rax		# (nj & ~7) * 8 = 8-column region size
	addq	%rax, %rdx		# end pointer of that region
	cmpq	%rdx, %rdi
	jae	.Lblock_left

	# ============ micro-kernel: 4 rows x 8 columns ============
	leaq	(%r14,%r13), %r8	# A row 1
	leaq	(%r8,%r13), %r9		# A row 2
	leaq	(%r9,%r13), %r10	# A row 3
	movq	%r14, %rax		# A row 0
	leaq	(%rdi,%r12,2), %rdx
	addq	%r12, %rdx		# C row 3

	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	(%rdi,%r12), %ymm2
	vmovupd	32(%rdi,%r12), %ymm3
	vmovupd	(%rdi,%r12,2), %ymm4
	vmovupd	32(%rdi,%r12,2), %ymm5
	vmovupd	(%rdx), %ymm6
	vmovupd	32(%rdx), %ymm7

	vmulpd	%ymm13, %ymm0, %ymm0	# C = beta * C, once per element
	vmulpd	%ymm13, %ymm1, %ymm1
	vmulpd	%ymm13, %ymm2, %ymm2
	vmulpd	%ymm13, %ymm3, %ymm3
	vmulpd	%ymm13, %ymm4, %ymm4
	vmulpd	%ymm13, %ymm5, %ymm5
	vmulpd	%ymm13, %ymm6, %ymm6
	vmulpd	%ymm13, %ymm7, %ymm7

	movq	%rsi, %r11		# B pointer for k = 0
	movq	0(%rsp), %rcx		# nk
.Lk48_k:
	vmulsd	(%rax), %xmm12, %xmm8	# alpha * A[i+0][k]
	vmulsd	(%r8), %xmm12, %xmm9
	vmulsd	(%r9), %xmm12, %xmm10
	vmulsd	(%r10), %xmm12, %xmm11
	vbroadcastsd %xmm8, %ymm8
	vbroadcastsd %xmm9, %ymm9
	vbroadcastsd %xmm10, %ymm10
	vbroadcastsd %xmm11, %ymm11

	vmovupd	(%r11), %ymm14		# B[k][j .. j+4)
	vmulpd	%ymm8, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm9, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm10, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm11, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6

	vmovupd	32(%r11), %ymm14	# B[k][j+4 .. j+8)
	vmulpd	%ymm8, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm9, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm10, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm11, %ymm14, %ymm15
	vaddpd	%ymm15, %ymm7, %ymm7

	addq	$8, %rax
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	%r12, %r11
	decq	%rcx
	jnz	.Lk48_k

	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, (%rdi,%r12)
	vmovupd	%ymm3, 32(%rdi,%r12)
	vmovupd	%ymm4, (%rdi,%r12,2)
	vmovupd	%ymm5, 32(%rdi,%r12,2)
	vmovupd	%ymm6, (%rdx)
	vmovupd	%ymm7, 32(%rdx)

	addq	$64, %rdi
	addq	$64, %rsi
	jmp	.Lk48_head
	# ============ end of the 4 x 8 micro-kernel ============

# ------------- leftover columns (0..7) of a 4-row block -------------
.Lblock_left:
	movq	%r12, %rax
	andq	$56, %rax		# (nj & 7) * 8 bytes
	testq	%rax, %rax
	jz	.Lblock_after

	movq	8(%rsp), %r15
	movq	%r12, %rdx
	andq	$-64, %rdx
	addq	%rdx, %r15		# r15 = C[i][jstart]
	leaq	(%r15,%rax), %r10	# r10 = one past the range (C[i][nj])
	movq	%rbp, %r11
	addq	%rdx, %r11		# r11 = B[0][jstart]
	movq	16(%rsp), %r14		# r14 = A[i][0]
	movq	$4, %r8			# 4 rows for the row driver
	movq	$0, 24(%rsp)		# afterwards: back to the block loop
	jmp	.Ldrv_row

# ------------- advance to the next 4-row block -------------
.Lblock_after:
	movq	8(%rsp), %rdx
	leaq	(%rdx,%r12,4), %rdx
	movq	%rdx, 8(%rsp)		# C += 4 rows
	movq	16(%rsp), %rdx
	leaq	(%rdx,%r13,4), %rdx
	movq	%rdx, 16(%rsp)		# A += 4 rows
	subq	$4, %rbx
	jmp	.Lrows

# ------------- last 1..3 rows: whole rows -------------
.Ltail:
	testq	%rbx, %rbx
	jz	.Ldone
	movq	8(%rsp), %r15		# r15 = C[i][0]
	leaq	(%r15,%r12), %r10	# r10 = end of the C row
	movq	%rbp, %r11		# r11 = B[0][0]
	movq	16(%rsp), %r14		# r14 = A[i][0]
	movq	%rbx, %r8		# 1..3 rows for the row driver
	movq	$1, 24(%rsp)		# afterwards: finished
	jmp	.Ldrv_row

# ==================== generic row driver ====================
#  r8  = number of rows still to do in this invocation
#  r15 = C pointer of the current row, first column of the range
#  r10 = one past the last column of the range of the current row
#  r11 = B pointer of the first column of the range (identical for all rows)
#  r14 = A pointer of the current row (A[i][0])
#  r12 = nj*8, r13 = nk*8, 0(%rsp) = nk, ymm13 = beta, xmm12 = alpha
#
#  Clobbers rax, rcx, rdx, rdi, rsi and xmm/ymm registers other than
#  xmm12 and ymm13.  r8/r10/r11/r14/r15 are preserved by the chunks, so
#  the column dispatch can run over the whole row.
#
#  Every chunk scales its own elements with beta exactly once and then
#  accumulates the k terms in increasing k, exactly like the reference.

.Ldrv_row:
	movq	%r15, %rdi		# C pointer of this row's range
	movq	%r11, %rsi		# B pointer of this row's range

.Ldrv_head:
	movq	%r10, %rdx
	subq	%rdi, %rdx		# bytes left in this row's range
	cmpq	$64, %rdx
	jb	.Ldrv_chk4

	# ---------------- 8 columns ----------------
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmulpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm13, %ymm1, %ymm1
	movq	%r14, %rax
	movq	%rsi, %rdx
	movq	0(%rsp), %rcx
.Ldrv_k8:
	vmulsd	(%rax), %xmm12, %xmm2
	vbroadcastsd %xmm2, %ymm3
	vmovupd	(%rdx), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	32(%rdx), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$8, %rax
	addq	%r12, %rdx
	decq	%rcx
	jnz	.Ldrv_k8
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %rsi
	jmp	.Ldrv_head

.Ldrv_chk4:
	cmpq	$32, %rdx
	jb	.Ldrv_chk2

	# ---------------- 4 columns ----------------
	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm13, %ymm0, %ymm0
	movq	%r14, %rax
	movq	%rsi, %rdx
	movq	0(%rsp), %rcx
.Ldrv_k4:
	vmulsd	(%rax), %xmm12, %xmm1
	vbroadcastsd %xmm1, %ymm2
	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$8, %rax
	addq	%r12, %rdx
	decq	%rcx
	jnz	.Ldrv_k4
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	jmp	.Ldrv_head

.Ldrv_chk2:
	cmpq	$16, %rdx
	jb	.Ldrv_chk1

	# ---------------- 2 columns ----------------
	vmovupd	(%rdi), %xmm0
	vmulpd	%xmm13, %xmm0, %xmm0
	movq	%r14, %rax
	movq	%rsi, %rdx
	movq	0(%rsp), %rcx
.Ldrv_k2:
	vmulsd	(%rax), %xmm12, %xmm1
	vbroadcastsd %xmm1, %ymm2
	vmovupd	(%rdx), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	addq	$8, %rax
	addq	%r12, %rdx
	decq	%rcx
	jnz	.Ldrv_k2
	vmovupd	%xmm0, (%rdi)
	addq	$16, %rdi
	addq	$16, %rsi
	jmp	.Ldrv_head

.Ldrv_chk1:
	cmpq	$8, %rdx
	jb	.Ldrv_row_next

	# ---------------- 1 column ----------------
	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	movq	%r14, %rax
	movq	%rsi, %rdx
	movq	0(%rsp), %rcx
.Ldrv_k1:
	vmulsd	(%rax), %xmm12, %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	addq	%r12, %rdx
	decq	%rcx
	jnz	.Ldrv_k1
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	jmp	.Ldrv_head

	# ---------------- next row of the driver ----------------
.Ldrv_row_next:
	addq	%r12, %r15		# next C row
	addq	%r12, %r10		# end of the next row's range
	addq	%r13, %r14		# next A row
	decq	%r8
	jnz	.Ldrv_row

	cmpq	$0, 24(%rsp)
	jne	.Ldone
	jmp	.Lblock_after

# ======================= epilogue =======================
.Ldone:
	vzeroupper
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
