	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = B
	# xmm0 = alpha

	# r12 = n & -4 (vector part count in elements)
	movq	%rsi, %r12
	andq	$-4, %r12

	# Broadcast alpha to ymm0
	vbroadcastsd	%xmm0, %ymm0

	# i = 0
	movq	$0, %r9
	# r8 = B (row 0 of B)
	movq	%rcx, %r8
	# r13 = 8*n
	movq	%rsi, %r13
	salq	$3, %r13

.Lrow_loop:
	# Check i < m
	cmpq	%r9, %rdi
	je	.Ldone

	# k loop: k from i+1 to m-1
	# r11 = k
	leaq	1(%r9), %r11
	# If k >= m, skip k loop
	cmpq	%r11, %rdi
	jge	.Lno_k

.Lk_loop:
	# Load A[k][i]: address = A + 8*(k*m + i)
	movq	%rdi, %rax
	imulq	%r11, %rax
	addq	%r9, %rax
	salq	$3, %rax
	addq	%rdx, %rax

	# Load A[k][i] and broadcast to ymm
	movsd	(%rax), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	# r14 = B + 8*n*k (row k of B)
	movq	%rsi, %r14
	imulq	%r11, %r14
	salq	$3, %r14
	addq	%rcx, %r14

	# Vector part: j = 0 to r12-1 step 4
	movq	$0, %rax
.Lvec_inner:
	cmpq	%r12, %rax
	je	.Lvec_done

	# Load B[k][j..j+3] from row k
	vmovupd	(%r14,%rax,8), %ymm2
	# Multiply by A[k][i] (ymm1)
	vmulpd	%ymm1, %ymm2, %ymm2
	# Load B[i][j..j+3]
	vmovupd	(%r8,%rax,8), %ymm3
	# Add
	vaddpd	%ymm2, %ymm3, %ymm3
	# Store back to B[i][j..j+3]
	vmovupd	%ymm3, (%r8,%rax,8)

	# Advance j by 4
	addq	$4, %rax
	jmp	.Lvec_inner
.Lvec_done:

	# Scalar tail: j from r12 to n-1
	movq	%r12, %rax
.Lscalar_inner:
	cmpq	%rsi, %rax
	je	.Lscalar_done

	# Load B[k][j]
	movsd	(%r14,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	# Load B[i][j]
	movsd	(%r8,%rax,8), %xmm3
	addsd	%xmm2, %xmm3
	# Store
	movsd	%xmm3, (%r8,%rax,8)

	addq	$1, %rax
	jmp	.Lscalar_inner
.Lscalar_done:

	# Advance k
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lk_loop

.Lno_k:
	# Scale row i by alpha (ymm0)
	# Vector part
	movq	$0, %rax
.Lscale_vec:
	cmpq	%r12, %rax
	je	.Lscale_vec_done
	vmovupd	(%r8,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_vec_done:

	# Scalar tail
	movq	%r12, %rax
.Lscale_scalar:
	cmpq	%rsi, %rax
	je	.Lscale_scalar_done
	movsd	(%r8,%rax,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%r8,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_scalar
.Lscale_scalar_done:

	# Advance i
	addq	$1, %r9
	# Advance r8 to next row: r8 += 8*n
	addq	%r13, %r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
