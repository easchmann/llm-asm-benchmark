####################################################################
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B
#
# A and B are n x n row-major double arrays.
# Per timestep t:
#   B[1..n-2][1..n-2] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
#   A[1..n-2][1..n-2] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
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

.Lrow:
	addq	%r15, %r8
	addq	%r15, %r10
.Lrow_start:
	subq	$2, %rbp
	je	.Lpass_done

	# r8  -> &src[i][1]; r10 -> &dst[i][1]
	leaq	-8(%r8), %rdx           # left  column pointer
	leaq	8(%r8), %rcx            # right column pointer
	leaq	(%r8,%r15), %rax        # top   (i+1) row
	movq	%r8, %rsi
	subq	%r15, %rsi              # bot   (i-1) row

	movq	%r10, %rdi              # dest write pointer
	movl	%r12d, %r9d
	subl	$2, %r9d                # r9 = n-2 columns
	testq	%r9, %r9
	jle	.Lrow                   # (safety, shouldn't happen)

	# Process columns with 2-wide vectors where possible,
	# then a scalar tail.
	movq	%r9, %r11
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
	je	.Lrow

	movsd	(%r8), %xmm0
	addsd	(%rdx), %xmm0
	addsd	(%rcx), %xmm0
	addsd	(%rax), %xmm0
	addsd	(%rsi), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi)
	jmp	.Lrow

.Lpass_done:
	# ---------- PASS 2: A <- jacobi(B) ----------
	leaq	8(%r14), %r8            # r8  = &B[1][1]
	leaq	8(%r13), %r10           # r10 = &A[1][1]
	movq	%r12, %rbp              # row counter = n
	# Go straight into the row loop (the loop starts with the
	# row decrement at .Lrow_start; rows are advanced at .Lrow).
	# We need to iterate (n-2) rows starting at row 1, so just
	# fall into .Lrow_start which does subq $2, %rbp each time.
.Lrow2_start:
	subq	$2, %rbp
	je	.Ltstep_end

	leaq	-8(%r8), %rdx
	leaq	8(%r8), %rcx
	leaq	(%r8,%r15), %rax
	movq	%r8, %rsi
	subq	%r15, %rsi

	movq	%r10, %rdi
	movl	%r12d, %r9d
	subl	$2, %r9d
	testq	%r9, %r9
	jle	.Lrow2

	movq	%r9, %r11
	shrq	$1, %r11
	je	.Lscalar_tail2

.Lvec2:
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
	jnz	.Lvec2

.Lscalar_tail2:
	testb	$1, %r9b
	je	.Lrow2

	movsd	(%r8), %xmm0
	addsd	(%rdx), %xmm0
	addsd	(%rcx), %xmm0
	addsd	(%rax), %xmm0
	addsd	(%rsi), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi)

.Lrow2:
	addq	%r15, %r8
	addq	%r15, %r10
	jmp	.Lrow2_start

.Ltstep_end:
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
