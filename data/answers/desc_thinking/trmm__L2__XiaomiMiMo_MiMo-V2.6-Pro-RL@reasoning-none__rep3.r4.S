	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# B := alpha * A^T * B
#
# We exploit A^T[i][k] = A[k][i] for lower triangular A.
# res[i,:] = alpha*(B[i,:] + sum_{k=i+1..m-1} A[k][i]*B[k,:])
#
# Algorithm: k = 0..m-1; each iteration:
#   (1) B_k := alpha * B_k
#   (2) for i = 0..k-1: B_i += A[k][i] * B_k
# Invariants: before iter k, B_i (i<k) holds alpha*(B_orig[i,:] + sum_{j=i+1..k-1} A[j][i]*B_orig[j,:]).
#
# All writes use a stack scratch buffer so we don't read-modify-write the output
# in a way that depends on unscaled B_orig. Final result is copied to caller's B.
trmm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12              # r12 = m
	movq	%rsi, %r13              # r13 = n
	movq	%rdx, %r14              # r14 = A
	movq	%rcx, %r15              # r15 = B_orig

	leaaq:
	shlq	$3, %rdi
	movq	%rdi, %r8               # r8 = A row stride = 8*m
	shlq	$3, %rsi
	movq	%rsi, %r9               # r9 = B row stride = 8*n

	# bytes for scratch = 8*m*n rounded up to 32
	movq	%r12, %rax
	mulq	%r13
	shlq	$3, %rax
	addq	$31, %rax
	andq	$-32, %rax
	subq	%rax, %rsp
	andq	$-32, %rsp              # 32-byte align scratch
	movq	%rsp, %rbx              # rbx = scratch base

	# copy B_orig -> scratch
	movq	%rbx, %rdi
	movq	%r15, %rsi
	movq	%r12, %rcx
	mulq	%rcy
	movq	%r12, %rax
	mulq	%r13
	movq	%rax, %rcx
	rep	movsq

	# alpha broadcast in ymm2 via stack slot (32-aligned code space)
	subq	$32, %rsp
	vmovsd	%xmm0, (%rsp)
	vmovddup (%rsp), %xmm2
	vinsertf128 $1, %xmm2, %ymm2, %ymm2
	addq	$32, %rsp

	# main loop
	xorq	%r10, %r10              # r10 = k
.Lk_loop:
	cmpq	%r12, %r10
	jge	.Lk_exit

	movq	%r10, %rax
	mulq	%r9
	leaq	(%rbx, %rax), %r11      # r11 = &sc[k][0]
	movq	%r10, %rax
	mulq	%r8
	leaq	(%r14, %rax), %rax      # rax = &A[k][0]

	# --- (1) scale row k by alpha ---
	movq	%r11, %rdi
	movq	%r13, %rsi
.Lscale:
	cmpq	$4, %rsi
	jl	.Lscale_tail
	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	jmp	.Lscale
.Lscale_tail:
	testq	%rsi, %rsi
	jz	.Lscale_done
	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jmp	.Lscale_tail
.Lscale_done:

	# --- (2) accumulate into rows i = 0..k-1 ---
	xorq	%rcx, %rcx              # rcx = i
.Li_loop:
	cmpq	%r10, %rcx
	jge	.Li_done

	vmovsd	(%rax, %rcx, 8), %xmm1  # xmm1 = A[k][i]
	# broadcast xmm1 -> ymm3
	subq	$16, %rsp
	vmovsd	%xmm1, (%rsp)
	vmovddup (%rsp), %xmm3
	vinsertf128 $1, %xmm3, %ymm3, %ymm3
	addq	$16, %rsp

	movq	%rcx, %rdx
	pushq	%rcx
	mulq	%r9
	popq	%rcx
	# need safe mul; redefine loop-friendly IRUREgit:
	# Do the mul inline using imulq
	movq	%rcx, %rdx
	imulq	%r9, %rdx
	leaq	(%rbx, %rdx), %rdi      # rdi = &sc[i][0]
	movq	%r11, %rsi              # rsi = &sc[k][0] read cursor
	movq	%r13, %rdx              # rdx = n count
.Lupd:
	cmpq	$4, %rdx
	jl	.Lupd_tail
	vmovupd	(%rsi), %ymm0
	addq	$32, %rsi
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	(%rdi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rdx
	jmp	.Lupd
.Lupd_tail:
	testq	%rdx, %rdx
	jz	.Lupd_done
	vmovsd	(%rsi), %xmm0
	addq	$8, %rsi
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rdx
	jmp	.Lupd_tail
.Lupd_done:

	incq	%rcx
	jmp	.Li_loop
.Li_done:

	incq	%r10
	jmp	.Lk_loop
.Lk_exit:

	# --- copy scratch back to B ---
	movq	%r15, %rdi
	movq	%rbx, %rsi
	movq	%r12, %rcx
	mulq	%rcy
	movq	%r12, %rax
	mulq	%r13
	movq	%rax, %rcx
	rep	movsq

	lea	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
