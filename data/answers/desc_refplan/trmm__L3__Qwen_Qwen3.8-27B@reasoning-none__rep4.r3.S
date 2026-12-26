	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12

	# Arguments:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = B
	# xmm0 = alpha

	# r12 = n & -4 (vector part count in elements)
	movq	%rsi, %r12
	andq	$-4, %r12

	# i = 0
	movq	$0, %r9
	# r8 = B (row 0 of B)
	movq	%rcx, %r8
	# Precompute 8*n
	movq	%rsi, %r10
	imulq	$8, %r10
	# r10 = 8*n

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
	movsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2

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
	vmovupd	(%r14,%rax,8), %ymm3
	# Multiply by A[k][i] (ymm2)
	vmulpd	%ymm2, %ymm3, %ymm3
	# Load B[i][j..j+3]
	vmovupd	(%r8,%rax,8), %ymm4
	# Add
	vaddpd	%ymm3, %ymm4, %ymm4
	# Store back to B[i][j..j+3]
	vmovupd	%ymm4, (%r8,%rax,8)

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
	movsd	(%r14,%rax,8), %xmm3
	mulsd	%xmm2, %xmm3
	# Load B[i][j]
	movsd	(%r8,%rax,8), %xmm4
	addsd	%xmm3, %xmm4
	# Store
	movsd	%xmm4, (%r8,%rax,8)

	addq	$1, %rax
	jmp	.Lscalar_inner
.Lscalar_done:

	# Advance k
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lk_loop

.Lno_k:
	# Scale row i by alpha
	# Vector part
	movq	$0, %rax
.Lscale_vec:
	cmpq	%r12, %rax
	je	.Lscale_vec_done
	vmovupd	(%r8,%rax,8), %ymm3
	vinsertf128	$0, %xmm0, %ymm3, %ymm5
	vunpcklpd	%ymm5, %ymm5, %ymm5
	vunpckhpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_vec_done:

	# Scalar tail
	movq	%r12, %rax
.Lscale_scalar:
	cmpq	%rsi, %rax
	je	.Lscale_scalar_done
	movsd	(%r8,%rax,8), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r8,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_scalar
.Lscale_scalar_done:

	# Advance i
	addq	$1, %r9
	# Advance r8 to next row: r8 += 8*n
	addq	%r10, %r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
