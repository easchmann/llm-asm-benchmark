	.file	"syrk.S"
	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64 calling convention:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Strategy: for each row i, first scale C[i][0..i] by beta (vectorized
# over the contiguous row), then for each k accumulate
# C[i][j] += (alpha*A[i][k]) * A[j][k] for j = 0..i.  The inner loop is
# vectorized 4-wide over j; the strided A[j][k] column elements are
# assembled with vmovsd/vmovhpd/vinsertf128.  Per-element arithmetic is
# performed in the same order as the reference loops.

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# ymm5 = broadcast(beta)
	vunpcklpd	%xmm1, %xmm1, %xmm5
	vinsertf128	$1, %xmm5, %ymm5, %ymm5

	movq	%rsi, %r8
	shlq	$3, %r8			# r8 = 8*m = row stride of A in bytes

	xorl	%r12d, %r12d		# r12 = i = 0
	movq	%rdx, %rbx		# rbx = &C[i][0]
	movq	%rcx, %r14		# r14 = &A[i][0]

.Li_loop:
	leaq	1(%r12), %r11
	andq	$-4, %r11		# r11 = (i+1) rounded down to mult of 4

	# ---- scale C[i][0..i] by beta ----
	xorl	%r13d, %r13d		# r13 = j = 0
.Lscale_vec:
	cmpq	%r11, %r13
	jge	.Lscale_rem
	vmovupd	(%rbx,%r13,8), %ymm4
	vmulpd	%ymm4, %ymm5, %ymm4
	vmovupd	%ymm4, (%rbx,%r13,8)
	addq	$4, %r13
	jmp	.Lscale_vec
.Lscale_rem:
	cmpq	%r12, %r13
	jg	.Lscale_done
	vmovsd	(%rbx,%r13,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%r13,8)
	incq	%r13
	jmp	.Lscale_rem
.Lscale_done:

	# ---- accumulate: for k, C[i][j] += alpha*A[i][k]*A[j][k] ----
	xorl	%r10d, %r10d		# r10 = k = 0
.Lk_loop:
	cmpq	%rsi, %r10
	jge	.Lk_done

	# a = alpha * A[i][k]
	vmovsd	(%r14,%r10,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3	# xmm3 = a (scalar)
	# ymm3 = broadcast(a)
	vunpcklpd	%xmm3, %xmm3, %xmm6
	vinsertf128	$1, %xmm6, %ymm6, %ymm3

	leaq	(%rcx,%r10,8), %r9	# r9 = &A[j][k] (walking, j = 0)
	xorl	%r13d, %r13d		# j = 0

	# --- 4 j's at a time ---
.Lj_vec:
	cmpq	%r11, %r13
	jge	.Lj_rem
	# ymm4 = [A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]]
	vmovsd	(%r9), %xmm4
	vmovhpd	(%r9,%r8), %xmm4, %xmm4
	leaq	(%r9,%r8,2), %rax	# rax = &A[j+2][k]
	vmovsd	(%rax), %xmm6
	vmovhpd	(%rax,%r8), %xmm6, %xmm6
	vinsertf128	$1, %xmm6, %ymm4, %ymm4
	leaq	(%rax,%r8,2), %r9	# r9 = &A[j+4][k]

	vmulpd	%ymm4, %ymm3, %ymm6	# ymm6 = a * A[j..j+3][k]
	vmovupd	(%rbx,%r13,8), %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, (%rbx,%r13,8)
	addq	$4, %r13
	jmp	.Lj_vec

	# --- remaining j's (up to 3) ---
.Lj_rem:
	cmpq	%r12, %r13
	jg	.Lj_done
	vmovsd	(%r9), %xmm4		# A[j][k]
	vmulsd	%xmm4, %xmm3, %xmm4	# a * A[j][k]
	vaddsd	(%rbx,%r13,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%r13,8)
	addq	%r8, %r9		# r9 = &A[j+1][k]
	incq	%r13
	jmp	.Lj_rem
.Lj_done:
	incq	%r10
	jmp	.Lk_loop
.Lk_done:

	# advance to row i+1
	leaq	(%rbx,%rdi,8), %rbx	# &C[i+1][0]
	leaq	(%r14,%rsi,8), %r14	# &A[i+1][0]
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Li_loop

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
