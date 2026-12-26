	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# System V AMD64:
	#   rdi  = m  (long)
	#   rsi  = n  (long)
	#   xmm0 = alpha (double)
	#   rcx  = A  (const double*, m x m row-major, unit lower triangular)
	#   r8   = B  (double*, m x n row-major, in/out)
	#
	# Compute B <- alpha * A^T * B.
	# A is unit lower triangular: A[i,i] = 1 and only A[k,i] with k > i matter.
	# So A^T is unit upper triangular and
	#   result[i,:] = alpha * ( B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:] ).
	# Evaluating i from m-1 down to 0 uses already-finalized rows B[k,:] for k > i.

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jle	.Ldone

	# r15 = row stride of A in bytes = m * 8
	movq	%rdi, %r15
	salq	$3, %r15

	# r14 = row stride of B in bytes = n * 8
	movq	%rsi, %r14
	salq	$3, %r14

	# ymm15 = alpha broadcast to 4 doubles
	vbroadcastsd	%xmm0, %ymm15

	# r12 = i = m - 1
	movq	%rdi, %r12
	decq	%r12

.Li_loop:
	# r13 = k = i + 1
	movq	%r12, %r13
	incq	%r13

	# r11 = &B[i, 0]
	movq	%r12, %r11
	imulq	%r14, %r11
	addq	%r8, %r11

	cmpq	%rdi, %r13
	jge	.Li_scale

	# rbp = vector limit for j = n & ~3 (indexes start of last full 4-block)
	movq	%rsi, %rbp
	andq	$-4, %rbp

.Lk_loop:
	# r10 = &B[k, 0]
	movq	%r13, %r10
	imulq	%r14, %r10
	addq	%r8, %r10

	# rax = byte offset of A[k, i] = k*m*8 + i*8
	movq	%r13, %rax
	imulq	%r15, %rax
	leaq	(%rax, %r12, 8), %rax
	vmovsd	(%rcx, %rax), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	xorl	%ebx, %ebx
.Lj_vec:
	cmpq	%rbp, %rbx
	jge	.Lj_vec_done
	vmovupd	(%r11, %rbx, 8), %ymm2
	vmulpd	(%r10, %rbx, 8), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11, %rbx, 8)
	addq	$4, %rbx
	jmp	.Lj_vec

.Lj_vec_done:
	cmpq	%rsi, %rbx
	jge	.Lk_next
.Lj_scr:
	vmovsd	(%r11, %rbx, 8), %xmm2
	vmovsd	(%r10, %rbx, 8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11, %rbx, 8)
	incq	%rbx
	cmpq	%rsi, %rbx
	jl	.Lj_scr

.Lk_next:
	incq	%r13
	cmpq	%rdi, %r13
	jl	.Lk_loop

.Li_scale:
	xorl	%ebx, %ebx
	movq	%rsi, %rbp
	andq	$-4, %rbp
.Lscale_vec:
	cmpq	%rbp, %rbx
	jge	.Lscale_vec_done
	vmovupd	(%r11, %rbx, 8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11, %rbx, 8)
	addq	$4, %rbx
	jmp	.Lscale_vec

.Lscale_vec_done:
	cmpq	%rsi, %rbx
	jge	.Li_next
.Lscale_scr:
	vmovsd	(%r11, %rbx, 8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11, %rbx, 8)
	incq	%rbx
	cmpq	%rsi, %rbx
	jl	.Lscale_scr

.Li_next:
	decq	%r12
	jns	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
