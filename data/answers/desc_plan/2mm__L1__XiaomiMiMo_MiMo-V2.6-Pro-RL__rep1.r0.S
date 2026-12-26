# ---------------------------------------------------------------------------
# mm2 : two-phase matrix multiply/update, x86-64, AT&T, SysV AMD64 ABI
#
#   void mm2(long ni, long nj, long nk, long nl,
#            double alpha, double beta,
#            double *tmp, const double *A, const double *B,
#            const double *C, double *D);
#
#   phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]      (k = 0..nk-1)
#   phase 2:  D[i][l]   = beta  * D[i][l] + sum_k tmp[i][k]*C[k][l]  (k = 0..nj-1)
#
# All matrices are row-major.  Element (i,j) of a matrix with 'c' columns is
# at byte offset 8*(i*c + j).
#
# Entry arguments:  ni=rdi nj=rsi nk=rdx nl=rcx  alpha=xmm0 beta=xmm1
#                   tmp=r8  A=r9  B=[rsp+8]  C=[rsp+16]  D=[rsp+24]
#
# Vectorisation:
#   * 256-bit AVX (4 doubles) for 4 contiguous column blocks,
#   * 128-bit (2 doubles) for a 2-column remainder,
#   * scalar 64-bit for a final odd column.
#   Every output element is written exactly once; accumulators are built over
#   the k dimension in increasing order (single accumulator), which reproduces
#   the natural scalar double arithmetic of the formulas (no FMA is used).
#   No alignment is assumed: all vector accesses use unaligned forms.
# ---------------------------------------------------------------------------

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# after the 6 pushes:  B=[rsp+56]  C=[rsp+64]  D=[rsp+72]

	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %r15		# r15 = nl
	movq	%r8,  %rbx		# rbx = tmp
	movq	%r9,  %rbp		# rbp = A

	vbroadcastsd	%xmm0, %ymm15	# ymm15 = alpha in all 4 lanes
	vbroadcastsd	%xmm1, %ymm14	# ymm14 = beta  in all 4 lanes
	# (the 128-bit forms xmm15/xmm14 hold {alpha,alpha} / {beta,beta},
	#  and their low 64 bits hold alpha / beta for the scalar paths)

	# =====================================================================
	#  PHASE 1 :  tmp = alpha * (A * B)
	#        tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# =====================================================================
	movq	56(%rsp), %rcx		# rcx = B
	movq	%rbp, %rsi		# rsi = a_row
	movq	%rbx, %rdi		# rdi = t_row
	movq	%r12, %rdx		# row counter (i)

.Lrow1:
	movq	%r13, %r11
	shrq	$2, %r11		# number of 4-column AVX blocks
	xorq	%r10, %r10		# byte offset of the current column block
	testq	%r11, %r11
	je	.L1tail

	.p2align 4
.L1blk:
	movq	%rsi, %r8		# pa = &A[i][0]
	leaq	(%rcx,%r10), %r9	# pb = &B[0][j]
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0.0
	movq	%r14, %rax		# k counter = nk
	.p2align 4
.L1k4:
	vbroadcastsd	(%r8), %ymm1	# A[i][k] in all lanes
	vmovupd	(%r9), %ymm2		# B[k][j .. j+3]
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$8, %r8			# A[i][k+1]
	leaq	(%r9,%r13,8), %r9	# B[k+1][j]  (row stride 8*nj)
	decq	%rax
	jnz	.L1k4
	vmulpd	%ymm0, %ymm15, %ymm0	# * alpha
	vmovupd	%ymm0, (%rdi,%r10)	# tmp[i][j .. j+3]
	addq	$32, %r10
	decq	%r11
	jnz	.L1blk

.L1tail:
	# ----- 2-column remainder (if nj & 2 != 0) -----
	movq	%r13, %rax
	andq	$3, %rax
	testq	$2, %rax
	je	.L1odd
	movq	%rsi, %r8
	leaq	(%rcx,%r10), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r14, %rax
.L1k2:
	vmovddup	(%r8), %xmm1	# A[i][k] in both lanes
	vmovupd	(%r9), %xmm2		# B[k][j .. j+1]
	vmulpd	%xmm2, %xmm1, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	addq	$8, %r8
	leaq	(%r9,%r13,8), %r9
	decq	%rax
	jnz	.L1k2
	vmulpd	%xmm0, %xmm15, %xmm0	# * alpha
	vmovupd	%xmm0, (%rdi,%r10)
	addq	$16, %r10

.L1odd:
	# ----- final odd column (if nj & 1 != 0) -----
	movq	%r13, %rax
	andq	$1, %rax
	je	.L1row_next
	movq	%rsi, %r8
	leaq	(%rcx,%r10), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r14, %rax
.L1k1:
	vmovsd	(%r8), %xmm1		# A[i][k]
	vmulsd	(%r9), %xmm1, %xmm1	# * B[k][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r8
	leaq	(%r9,%r13,8), %r9
	decq	%rax
	jnz	.L1k1
	vmulsd	%xmm0, %xmm15, %xmm0	# * alpha
	vmovsd	%xmm0, (%rdi,%r10)

.L1row_next:
	leaq	(%rsi,%r14,8), %rsi	# a_row += 8*nk
	leaq	(%rdi,%r13,8), %rdi	# t_row += 8*nj
	decq	%rdx
	jnz	.Lrow1

	# =====================================================================
	#  PHASE 2 :  D = beta * D + tmp * C
	#        D[i][l] = beta*D[i][l] + sum_k tmp[i][k] * C[k][l]   (k = 0..nj-1)
	# =====================================================================
	movq	64(%rsp), %rcx		# rcx = C
	movq	72(%rsp), %rdi		# rdi = d_row = D
	movq	%rbx, %rsi		# rsi = t_row = tmp
	movq	%r12, %rdx		# row counter (i)

.Lrow2:
	movq	%r15, %r11
	shrq	$2, %r11		# number of 4-column AVX blocks
	xorq	%r10, %r10
	testq	%r11, %r11
	je	.L2tail

	.p2align 4
.L2blk:
	movq	%rsi, %r8		# pt = &tmp[i][0]
	leaq	(%rcx,%r10), %r9	# pc = &C[0][l]
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r13, %rax		# k counter = nj
	.p2align 4
.L2k4:
	vbroadcastsd	(%r8), %ymm1	# tmp[i][k]
	vmovupd	(%r9), %ymm2		# C[k][l .. l+3]
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$8, %r8			# tmp[i][k+1]
	leaq	(%r9,%r15,8), %r9	# C[k+1][l]  (row stride 8*nl)
	decq	%rax
	jnz	.L2k4
	vmovupd	(%rdi,%r10), %ymm3	# old D[i][l .. l+3]
	vmulpd	%ymm3, %ymm14, %ymm3	# * beta
	vaddpd	%ymm3, %ymm0, %ymm0	# + sum
	vmovupd	%ymm0, (%rdi,%r10)
	addq	$32, %r10
	decq	%r11
	jnz	.L2blk

.L2tail:
	# ----- 2-column remainder (if nl & 2 != 0) -----
	movq	%r15, %rax
	andq	$3, %rax
	testq	$2, %rax
	je	.L2odd
	movq	%rsi, %r8
	leaq	(%rcx,%r10), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r13, %rax
.L2k2:
	vmovddup	(%r8), %xmm1
	vmovupd	(%r9), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	addq	$8, %r8
	leaq	(%r9,%r15,8), %r9
	decq	%rax
	jnz	.L2k2
	vmovupd	(%rdi,%r10), %xmm3
	vmulpd	%xmm3, %xmm14, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0
	vmovupd	%xmm0, (%rdi,%r10)
	addq	$16, %r10

.L2odd:
	# ----- final odd column (if nl & 1 != 0) -----
	movq	%r15, %rax
	andq	$1, %rax
	je	.L2row_next
	movq	%rsi, %r8
	leaq	(%rcx,%r10), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r13, %rax
.L2k1:
	vmovsd	(%r8), %xmm1
	vmulsd	(%r9), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r8
	leaq	(%r9,%r15,8), %r9
	decq	%rax
	jnz	.L2k1
	vmovsd	(%rdi,%r10), %xmm3
	vmulsd	%xmm3, %xmm14, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%r10)

.L2row_next:
	leaq	(%rsi,%r13,8), %rsi	# t_row += 8*nj
	leaq	(%rdi,%r15,8), %rdi	# d_row += 8*nl
	decq	%rdx
	jnz	.Lrow2

	# -----------------------------------------------------------------
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
