####################################################################
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B
####################################################################

	.text
	.globl jacobi2d
	.p2align 4
	.type jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx              # rbx = tsteps
	movq	%rsi, %r12              # r12 = n
	movq	%rdx, %r13              # r13 = A
	movq	%rcx, %r14              # r14 = B

	cmpq	$1, %rbx
	jl	.Lexit
	cmpq	$3, %r12
	jl	.Lexit

	movabsq	$0x3FC999999999999A, %rax
	movq	%rax, %xmm2
	movddup	%xmm2, %xmm2            # xmm2 = [0.2, 0.2]

	leaq	(,%r12,8), %r15         # r15 = 8n (row stride in bytes)

.Ltstep:
	# ---------- PASS 1: B <- jacobi(A) ----------
	leaq	8(%r13), %r8            # r8  = &A[1][1]
	leaq	8(%r14), %r10           # r10 = &B[1][1]
	movq	%r12, %rbp              # row counter = n
	jmp	.Lrow_start

.Lstencil_row_body:
	# entry here after pass setup: r8, r10, rbp set
.Lrow_start:
	subq	$2, %rbp
	je	.Lpass_done

.Lrow:
	# r8  -> &src[i][1]; r10 -> &dst[i][1]
	leaq	-8(%r8), %rdx           # left  column pointer
	leaq	8(%r8), %rcx            # right column pointer
	leaq	(%r8,%r15), %rax        # top   (i+1) row
	movq	%r8, %rsi
	subq	%r15, %rsi              # bot   (i-1) row

	movq	%r10, %rdi              # dest write pointer
	movl	%r12d, %r9d
	subl	$2, %r9d                # n-2 columns
	incq	%r9                     # ensure > 0

	# Process columns with 2-wide vectors where possible,
	# then a scalar tail.
	movl	%r9d, %r11d
	shrq	$1, %r11                # r11 = (n-2)/2  vector iters
	je	.Lscalar_tail

.Lvec:
	movupd	(%r8), %xmm0
	addpd	(%rdx), %xmm0
	addpd	(%rcx), %xmm0
	addpd	(%rax), %xmm0
	addpd	(%rsi), %xmm0
	mulpd	%xmm2, %xmm0
	movupd	%xmm0, (%rdi)
	addq	$16, %r8
	addq	$16, %rdx
	addq	$16, %rcx
	addq	$16, %rax
	addq	$16, %rsi
	addq	$16, %rdi
	decq	%r11
	jnz	.Lvec

.Lscalar_tail:
	testb	$1, %r9b
	je	.Lrow_next

	movsd	(%r8), %xmm0
	addsd	(%rdx), %xmm0
	addsd	(%rcx), %xmm0
	addsd	(%rax), %xmm0
	addsd	(%rsi), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi)

.Lrow_next:
	addq	%r15, %r8
	addq	%r15, %r10
	jmp	.Lrow

.Lpass_done:
	# ---------- PASS 2: A <- jacobi(B) ----------
	leaq	8(%r14), %r8            # r8  = &B[1][1]
	leaq	8(%r13), %r10           # r10 = &A[1][1]
	movq	%r12, %rbp              # row counter = n
	subq	$2, %rbp
	je	.Ltstep_next

	# Reuse the exact same row loop body by falling into it.
	# (We just duplicated the entry setup; jump to .Lrow.)
	jmp	.Lrow

.Ltstep_next:
	decq	%rbx
	jnz	.Ltstep

.Lexit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size jacobi2d, .-jacobi2d
