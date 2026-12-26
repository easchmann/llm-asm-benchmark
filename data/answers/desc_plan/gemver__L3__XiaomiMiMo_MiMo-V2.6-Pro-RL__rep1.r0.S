/* gemver: x86-64 (System V ABI), GNU as, AT&T syntax. SSE2/AVX/AVX2 only.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is n x n, row-major.  Four phases, in this order:
 *   P1: for i,j : A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   P2: for i,j : x[i]    += (beta * A[j][i]) * y[j]
 *   P3: for i   : x[i]    += z[i]
 *   P4: for i,j : w[i]    += (alpha * A[i][j]) * x[j]
 *
 * No FMA instructions are used anywhere, so every element sees exactly the
 * operation order of the C expressions above.
 *
 * Register conventions inside the function:
 *   rbx = n, rbp = 8*n (row stride), r12 = A, r13 = x, r14 = w
 *   xmm0 = alpha, xmm1 = beta   (preserved through the whole function)
 * All inner loops are streamed row-major: a 4-wide AVX part (n>>2 blocks)
 * plus a 1-wide scalar tail of n&3 elements starting at byte offset 8*(n&~3).
 */

	.file	"gemver.S"
	.text
	.p2align 4,,15
	.globl	gemver
	.type	gemver, @function
gemver:
	# ------------------------------- prologue --------------------------------
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# after 6 pushes the stack arguments are at:
	#   w = [rsp+56], x = [rsp+64], y = [rsp+72], z = [rsp+80]

	movq	%rdi, %rbx		# rbx = n
	movq	%rdi, %rbp
	salq	$3, %rbp		# rbp = 8*n  (A row stride / vector length)
	movq	%rsi, %r12		# r12 = A
	movq	56(%rsp), %r14		# r14 = w
	movq	64(%rsp), %r13		# r13 = x

	# ================== P1 : A += u1(x)v1 + u2(x)v2 =========================
	movq	%rdx, %rdi		# rdi = u1 (advances, 8 bytes per row)
	movq	%r8, %rsi		# rsi = u2 (advances, 8 bytes per row)
					# rcx = v1 (constant), r9 = v2 (constant)
	movq	%rbx, %r15
	shrq	$2, %r15		# r15 = vc = n >> 2
	movq	%rbx, %r8
	andq	$3, %r8			# r8  = rc = n & 3
	movq	%rbx, %rdx
	imulq	%rbp, %rdx
	addq	%r12, %rdx		# rdx = A + 8*n*n  (end pointer)
	movq	%r12, %r11		# r11 = current row of A

.Lp1_row:
	vbroadcastsd (%rdi), %ymm6	# ymm6 = u1[i]
	vbroadcastsd (%rsi), %ymm7	# ymm7 = u2[i]
	addq	$8, %rdi
	addq	$8, %rsi
	xorl	%r10d, %r10d		# byte offset inside the row
	movq	%r15, %rax
	testq	%rax, %rax
	je	.Lp1_tail
.Lp1_vec:
	vmovupd	(%r11,%r10), %ymm2		# A[i][j..j+3]
	vmulpd	(%rcx,%r10), %ymm6, %ymm3	# u1[i]*v1[j..]
	vmulpd	(%r9,%r10), %ymm7, %ymm4	# u2[i]*v2[j..]
	vaddpd	%ymm4, %ymm3, %ymm5		# sum of the two products
	vaddpd	%ymm5, %ymm2, %ymm2		# old A + sum
	vmovupd	%ymm2, (%r11,%r10)
	addq	$32, %r10
	decq	%rax
	jne	.Lp1_vec
.Lp1_tail:
	testq	%r8, %r8
	je	.Lp1_next
	movq	%r8, %rax
.Lp1_sclr:
	vmovsd	(%r11,%r10), %xmm2
	vmulsd	(%rcx,%r10), %xmm6, %xmm3
	vmulsd	(%r9,%r10), %xmm7, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%r10)
	addq	$8, %r10
	decq	%rax
	jne	.Lp1_sclr
.Lp1_next:
	addq	%rbp, %r11			# next row of A
	cmpq	%rdx, %r11
	jb	.Lp1_row

	# ============ P2 : x += beta * (A^T y)  (used updated A) =================
	# run as:  for j (rows of A) : for i : x[i] += beta*A[j][i]*y[j]
	# the per-i accumulation order j = 0..n-1 is preserved.
	movq	72(%rsp), %r15		# r15 = y
	vbroadcastsd %xmm1, %ymm12	# ymm12 = beta
	movq	%rbx, %rdx
	imulq	%rbp, %rdx
	addq	%r12, %rdx		# rdx = A + 8*n*n
	movq	%rbx, %r8
	andq	$3, %r8			# r8 = n & 3
	movq	%rbx, %rsi
	shrq	$2, %rsi		# rsi = n >> 2
	movq	%r12, %r11		# r11 = row j of A

.Lp2_row:
	vbroadcastsd (%r15), %ymm2	# ymm2 = y[j]
	addq	$8, %r15
	xorl	%r10d, %r10d
	movq	%rsi, %rax
	testq	%rax, %rax
	je	.Lp2_tail
.Lp2_vec:
	vmovupd	(%r11,%r10), %ymm3		# A[j][i..i+3]
	vmulpd	%ymm12, %ymm3, %ymm3		# beta * A[j][i..]
	vmulpd	%ymm2, %ymm3, %ymm3		# ... * y[j]
	vmovupd	(%r13,%r10), %ymm4		# x[i..i+3]
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%r10)
	addq	$32, %r10
	decq	%rax
	jne	.Lp2_vec
.Lp2_tail:
	testq	%r8, %r8
	je	.Lp2_next
	movq	%r8, %rax
.Lp2_sclr:
	vmovsd	(%r11,%r10), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3		# beta * A[j][i]
	vmulsd	%xmm2, %xmm3, %xmm3		# ... * y[j]
	vmovsd	(%r13,%r10), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%r10)
	addq	$8, %r10
	decq	%rax
	jne	.Lp2_sclr
.Lp2_next:
	addq	%rbp, %r11
	cmpq	%rdx, %r11
	jb	.Lp2_row

	# ======================= P3 : x += z ===================================
	movq	80(%rsp), %r15		# r15 = z
	xorl	%r10d, %r10d
	movq	%rbx, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	je	.Lp3_tail
.Lp3_vec:
	vmovupd	(%r13,%r10), %ymm2
	vaddpd	(%r15,%r10), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r10)
	addq	$32, %r10
	decq	%rax
	jne	.Lp3_vec
.Lp3_tail:
	movq	%rbx, %rax
	andq	$3, %rax
	testq	%rax, %rax
	je	.Lp4_start
.Lp3_sclr:
	vmovsd	(%r13,%r10), %xmm2
	vaddsd	(%r15,%r10), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r10)
	addq	$8, %r10
	decq	%rax
	jne	.Lp3_sclr

	# ================ P4 : w += alpha * A * x  (updated x) ==================
	# scalar, strictly in increasing j order for every row, so the rounding of
	# the running sum w[i] matches the C one exactly.  Blocks of 4 j's are used
	# to cut loop overhead, but the 4 terms are still added in order.
.Lp4_start:
	movq	%rbx, %rsi
	shrq	$2, %rsi		# rsi = n >> 2
	movq	%rbx, %r8
	andq	$3, %r8			# r8 = n & 3
	movq	%rbx, %rdx
	imulq	%rbp, %rdx
	addq	%r12, %rdx		# rdx = A + 8*n*n
	movq	%r12, %r11		# r11 = row i of A
	movq	%r14, %r9		# r9 = &w[i]

.Lp4_row:
	vmovsd	(%r9), %xmm2		# S = w[i]
	xorl	%r10d, %r10d
	movq	%rsi, %rax
	testq	%rax, %rax
	je	.Lp4_tail
.Lp4_vec:
	vmovsd	(%r11,%r10), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3		# alpha * A[i][j]
	vmulsd	(%r13,%r10), %xmm3, %xmm3	# ... * x[j]
	addq	$8, %r10
	vmovsd	(%r11,%r10), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	(%r13,%r10), %xmm4, %xmm4
	addq	$8, %r10
	vmovsd	(%r11,%r10), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5
	vmulsd	(%r13,%r10), %xmm5, %xmm5
	addq	$8, %r10
	vmovsd	(%r11,%r10), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vmulsd	(%r13,%r10), %xmm6, %xmm6
	addq	$8, %r10
	vaddsd	%xmm3, %xmm2, %xmm2		# in increasing j order
	vaddsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm6, %xmm2, %xmm2
	decq	%rax
	jne	.Lp4_vec
.Lp4_tail:
	testq	%r8, %r8
	je	.Lp4_store
	movq	%r8, %rax
.Lp4_sclr:
	vmovsd	(%r11,%r10), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmulsd	(%r13,%r10), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %r10
	decq	%rax
	jne	.Lp4_sclr
.Lp4_store:
	vmovsd	%xmm2, (%r9)		# w[i] = S
	addq	$8, %r9			# &w[i+1]
	addq	%rbp, %r11		# next row of A
	cmpq	%rdx, %r11
	jb	.Lp4_row

	# ------------------------------- epilogue -------------------------------
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
