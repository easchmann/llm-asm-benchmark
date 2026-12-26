# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B
# A is m x m unit lower triangular (row-major), B is m x n (row-major)
#
# System V: rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha

	.text
	.globl trmm

trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = m
	movq	%rsi, %r15		# r15 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B
	# xmm0 = alpha

	movq	$0, %rbx		# rbx = i = 0

.Louter:
	cmpq	%rbx, %r14
	jge	.Ldone

	movq	$0, %r11		# r11 = j = 0

.Lj_loop:
	cmpq	%r15, %r11
	jge	.Lnext_i

	# remaining = n - j
	movq	%r15, %rax
	subq	%r11, %rax		# rax = n - j
	cmpq	$4, %rax
	jl	.Lscalar_tail

	# --- Vector path: 4 elements ---
	# Compute base address for B[i][j]
	movq	%rbx, %r9
	imulq	%r15, %r9		# r9 = i * n
	addq	%r11, %r9		# r9 = i*n + j
	salq	$3, %r9		# r9 = byte offset
	addq	%r13, %r9		# r9 = &B[i][j]

	vmovupd	(%r9), %ymm1		# accumulator = B[i][j..j+3]

	# k loop: k from i+1 to m-1
	movq	%rbx, %r10
	addq	$1, %r10		# r10 = k = i+1

.Lk_loop:
	cmpq	%r10, %r14
	jge	.Lafter_k

	# Load A[k][i]
	movq	%r10, %rax
	imulq	%r14, %rax		# rax = k * m
	addq	%rbx, %rax		# rax = k*m + i
	salq	$3, %rax
	addq	%r12, %rax		# rax = &A[k][i]
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Load B[k][j..j+3]
	movq	%r10, %rax
	imulq	%r15, %rax		# rax = k * n
	addq	%r11, %rax		# rax = k*n + j
	salq	$3, %rax
	addq	%r13, %rax		# rax = &B[k][j]
	vmovupd	(%rax), %ymm3

	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	addq	$1, %r10
	jmp	.Lk_loop

.Lafter_k:
	vbroadcastsd	%xmm0, %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)

	addq	$4, %r11
	jmp	.Lj_loop

.Lscalar_tail:
	# remaining = n - j (in rax)
	movq	%rax, %r10		# r10 = count

.Lscalar_loop:
	testq	%r10, %r10
	jz	.Lj_done_scalar

	# j_cur = r11
	# Compute B[i][j] = alpha * (B[i][j] + sum A[k][i]*B[k][j])
	
	# Addr of B[i][j]
	movq	%rbx, %rax
	imulq	%r15, %rax
	addq	%r11, %rax
	salq	$3, %rax
	addq	%r13, %rax		# rax = &B[i][j]

	vmovsd	(%rax), %xmm1
	vmovsd	(%rax), %xmm4		# accumulator
	
	# k loop
	movq	%rbx, %r9
	addq	$1, %r9		# k = i+1

.Lscalar_k:
	cmpq	%r9, %r14
	jge	.Lscalar_k_done

	movq	%r9, %rcx
	imulq	%r14, %rcx
	addq	%rbx, %rcx
	salq	$3, %rcx
	addq	%r12, %rcx		# &A[k][i]
	vmovsd	(%rcx), %xmm5

	movq	%r9, %rcx
	imulq	%r15, %rcx
	addq	%r11, %rcx
	salq	$3, %rcx
	addq	%r13, %rcx		# &B[k][j]
	vmovsd	(%rcx), %xmm6

	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	addq	$1, %r9
	jmp	.Lscalar_k

.Lscalar_k_done:
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	addq	$1, %r11
	decq	%r10
	jmp	.Lscalar_loop

.Lj_done_scalar:
	# j is now = n, go to next i

.Lnext_i:
	addq	$1, %rbx
	jmp	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
