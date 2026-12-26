	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# B := alpha * A^T * B, A unit lower triangular (m x m), B (m x n), row-major.
#
# Row i of the result = alpha * ( B_orig[i,:] + sum_{k=i+1..m-1} A[k][i] * B_orig[k,:] ).
#
# We iterate k = 0 .. m-1 (reusing B as scratch):
#   1. replace row k of B by alpha * B[k,:]   (this becomes the alpha-scaled row k)
#   2. for each i < k: row i += A[k][i] * row k   (row k is already alpha-scaled,
#      and row i holds alpha * (B_orig[i,:] + sum_{j=i+1..k-1} A[j][i]*B_orig[j,:]),
#      so after this update row i = alpha*(B_orig[i,:] + sum_{j=i+1..k} A[j][i]*B_orig[j,:]).
#
# So after k = m-1 every row i holds alpha*(B_orig[i,:] + sum_{k=i+1..m-1} A[k][i]*B_orig[k,:]).
#
# Fully vectorized: row k is updated into rows i = 0..k-1, stride of 256 bits / 32 bits.
trmm:
	movq	%rdi, %r8               # r8 = m
	movq	%rsi, %r9               # r9 = n
	shlq	$3, %rdi                # rdi = m*8  (A row stride)
	shlq	$3, %rsi                # rsi = n*8  (B row stride)

	# alpha broadcast @ 32-lane @ double
	vbroadcastsd %xmm0, %ymm2     # ymm2 = alpha x4 (256-bit)  (ERR said operand mismatch)
	# -> Use AVX2 explicit form vmovddup + vshuff32x4 ?
	# The fix: vbroadcastsd must use ymm dest and an x86-64 address operand or xmm src.
	# GNU as: vbroadcastsd src -> dest where dest is a 256-bit reg and src xmm/m64.
	# The textual form "vbroadcastsd %xmm0, %ymm2" should be accepted... but in old GAS
	# the src must be memory or the MMX/XMM-to-YMM encoding requires AVX2.
	# Use vmovddup + vpermq fallback would be roundabout. Simplest reliable fix:
	# ---- broadcast using broadcast from memory stack slot ----

	# Store alpha on stack (aligned) and broadcast from memory.
	subq	$40, %rsp               # keep 16-byte alignment
	vmovsd	%xmm0, 32(%rsp)         # slot for alpha (offset 32 chosen to be particular)
	vbroadcastsd 32(%rsp), %ymm2   # ymm2 = alpha x4 doubles

	xorq	%r10, %r10              # r10 = k = 0
.Lk_loop:
	cmpq	%r8, %r10
	jge	.Lk_exit

	pushq	%rbx
	movq	%r10, %rax
	imulq	%rsi, %rax              # k * (n*8)
	leaq	(%rcx, %rax), %r11      # r11 = &B[k][0]
	movq	%r10, %rax
	imulq	%rdi, %rax              # k * (m*8)
	leaq	(%rdx, %rax), %r12      # r12 = &A[k][0]

	# ---------- scale row k by alpha (in place) ----------
	# We write a fresh copy of B[k,:] * alpha at B[k,:].
	movq	%r9, %rbx               # rbx = n
	movq	%r11, %rax
.Lscale_loop:
	vmovupd	(%rax), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rbx
	jge	.Lscale_loop

	movq	%r9, %rbx
	andq	$3, %rbx                # tail count
	testq	%rbx, %rbx
	jz	.Lscale_done
	# rax currently = &B[k][0] + 32*ceil(n/4) if n%4!=0... hmm.
	movq	%r9, %r13
	shrq	$2, %r13
	shlq	$5, %r13
	leaq	(%r11, %r13), %r14      # r14 = &B[k][0] + 32*(n/4)  i.e. tail start
.Lscale_tail_loop:
	vmovsd	(%r14), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)
	addq	$8, %r14
	decq	%rbx
	jnz	.Lscale_tail_loop
.Lscale_done:

	# ---------- accumulate row k into rows i = 0..k-1 ----------
	xorq	%r13, %r13              # r13 = i = 0
.Li_loop:
	cmpq	%r10, %r13
	jge	.Li_done

	vmovsd	(%r12, %r13, 8), %xmm1  # xmm1 = A[k][i]
	# 4-lane broadcast of xmm1 -> ymm3 using AVX2 32-bit shuffle trick? 
	# Simplest: store on stack and memory-broadcast, or use vpermq after vmovddup.
	# Use vpermq-safe: vmovddup xmm1 -> ymm3 (256-bit requires AVX; then vpermq).
	# Actually vmovddup with ymm dest broadcasts the low 8 bytes of each 16-byte lane,
	# which for a full scalar broadcast gives us {a,a,a,a} after vpermq shuffle.
	
	# Push the A[k][i] onto stack slot and broadcast from memory (all AVX-capable GAS):
	vmovsd	%xmm1, 24(%rsp)         # slot for A coefficient
	vbroadcastsd 24(%rsp), %ymm3   # ymm3 = aik x4

	movq	%r13, %rax
	imulq	%rsi, %rax
	leaq	(%rcx, %rax), %rax      # rax = &B[i][0]
	movq	%r11, %r14              # r14 = read cursor = &B[k][0]
	movq	%r9, %rbx               # rbx = n count
.Lupd_loop:
	vmovupd	(%r14), %ymm0
	addq	$32, %r14
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	(%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rbx
	jge	.Lupd_loop

	movq	%r9, %rbx
	andq	$3, %rbx
	testq	%rbx, %rbx
	jz	.Lupd_done
	movq	%r9, %r15
	shrq	$2, %r15
	shlq	$5, %r15
	leaq	(%r11, %r15), %r14      # tail start of row k
	movq	%r13, %r15
	imulq	%rsi, %r15
	leaq	(%rcx, %r15), %r15
	# rax currently at end of full block for row i;
	# recompute tail start of row i via r15:
.Lupd_tail_loop:
	vmovsd	(%r14), %xmm0
	addq	$8, %r14
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%r15), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)
	addq	$8, %r15
	decq	%rbx
	jnz	.Lupd_tail_loop

.Lupd_done:
	incq	%r13
	jmp	.Li_loop

.Li_done:
	popq	%rbx
	incq	%r10
	jmp	.Lk_loop

.Lk_exit:
	addq	$40, %rsp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
