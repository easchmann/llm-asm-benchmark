	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 calling convention:
#   Integer args: RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=tmp, R9=A, R10=B, R11=C, R12=D
#   Floating point args: XMM0=alpha, XMM1=beta

	.section .rodata
.Lzero_dbl:
	.quad 0.0
	.previous

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save all arguments to stack
	# Stack layout (from rbp):
	# rbp+0: saved rbp
	# rbp+8: saved r15
	# rbp+16: saved r14
	# rbp+24: saved r13
	# rbp+32: saved r12
	# rbp+40: saved rbx
	# rbp+48: ni
	# rbp+56: nj
	# rbp+64: nk
	# rbp+72: nl
	# rbp+80: alpha (8 bytes)
	# rbp+88: beta (8 bytes)
	# rbp+96: tmp
	# rbp+104: A
	# rbp+112: B
	# rbp+120: C
	# rbp+128: D

	movq	%rdi, 48(%rbp)		# ni
	movq	%rsi, 56(%rbp)		# nj
	movq	%rdx, 64(%rbp)		# nk
	movq	%rcx, 72(%rbp)		# nl
	movsd	%xmm0, 80(%rbp)		# alpha
	movsd	%xmm1, 88(%rbp)		# beta
	movq	%r8, 96(%rbp)		# tmp
	movq	%r9, 104(%rbp)		# A
	movq	%r10, 112(%rbp)		# B
	movq	%r11, 120(%rbp)		# C
	movq	%r12, 128(%rbp)		# D

	# Load loop variables
	movq	48(%rbp), %r12		# r12 = ni
	movq	56(%rbp), %r13		# r13 = nj
	movq	64(%rbp), %r14		# r14 = nk
	movq	72(%rbp), %r15		# r15 = nl
	movq	96(%rbp), %rbx		# rbx = tmp
	movq	104(%rbp), %r8		# r8 = A
	movq	112(%rbp), %r9		# r9 = B
	movq	120(%rbp), %r10		# r10 = C
	movq	128(%rbp), %r11		# r11 = D

	# Load alpha into xmm0, beta into xmm1
	movsd	80(%rbp), %xmm0		# xmm0 = alpha
	movsd	88(%rbp), %xmm1		# xmm1 = beta

	# Part 1: tmp = alpha * (A @ B)
	# i from 0 to ni
	movq	$0, %rax

.Li1_start:
	cmpq	%r12, %rax
	je	.Li1_done

	# j from 0 to nj
	movq	$0, %rcx

.Lj1_start:
	cmpq	%r13, %rcx
	je	.Lj1_done

	# tmp[i*nj + j] = 0
	movq	%rax, %rdx
	imulq	%r13, %rdx			# rdx = i * nj
	addq	%rcx, %rdx			# rdx = i*nj + j
	movsd	.Lzero_dbl, (%rbx, %rdx, 8)

	# k from 0 to nk
	movq	$0, %r8

.Lk1_start:
	cmpq	%r14, %r8
	je	.Lk1_done

	# A[i*nk + k]
	movq	%rax, %r10
	imulq	%r14, %r10			# r10 = i * nk
	addq	%r8, %r10			# r10 = i*nk + k

	# B[k*nj + j]
	movq	%r8, %r11
	imulq	%r13, %r11			# r11 = k * nj
	addq	%rcx, %r11			# r11 = k*nj + j

	# tmp[idx] += alpha * A[...] * B[...]
	movsd	(%r9, %r10, 8), %xmm2	# xmm2 = A[i*nk+k]
	mulsd	(%r11, %r9, 8), %xmm2	# xmm2 = A * B
	mulsd	%xmm0, %xmm2			# xmm2 = alpha * A * B
	addsd	%xmm2, (%rbx, %rdx, 8)	# tmp[idx] += alpha*A*B

	# r8++
	addq	$1, %r8
	jmp	.Lk1_start

.Lk1_done:
	# j++
	addq	$1, %rcx
	jmp	.Lj1_start

.Lj1_done:
	# i++
	addq	$1, %rax
	jmp	.Li1_start

.Li1_done:
	# Part 2: D = beta*D + tmp @ C
	# i from 0 to ni
	movq	$0, %rax

.Li2_start:
	cmpq	%r12, %rax
	je	.Li2_done

	# j from 0 to nl
	movq	$0, %rcx

.Lj2_start:
	cmpq	%r15, %rcx
	je	.Lj2_done

	# D[i*nl + j] *= beta
	movq	%rax, %rdx
	imulq	%r15, %rdx			# rdx = i * nl
	addq	%rcx, %rdx			# rdx = i*nl + j
	mulsd	%xmm1, (%r11, %rdx, 8)	# D[idx] *= beta

	# k from 0 to nj
	movq	$0, %r8

.Lk2_start:
	cmpq	%r13, %r8
	je	.Lk2_done

	# tmp[i*nj + k]
	movq	%rax, %r10
	imulq	%r13, %r10			# r10 = i * nj
	addq	%r8, %r10			# r10 = i*nj + k

	# C[k*nl + j]
	movq	%r8, %r11
	imulq	%r15, %r11			# r11 = k * nl
	addq	%rcx, %r11			# r11 = k*nl + j

	# D[idx] += tmp[...] * C[...]
	movsd	(%rbx, %r10, 8), %xmm2	# xmm2 = tmp[i*nj+k]
	mulsd	(%r10, %r10, 8), %xmm2	# Wait, wrong register. Let me fix.
	# Actually: B pointer is r9, but I need C pointer which is r10.
	# Let me reload: C is in r10
	movsd	(%rbx, %r10, 8), %xmm2	# xmm2 = tmp[i*nj+k]
	mulsd	(%r11, %r10, 8), %xmm2	# xmm2 = tmp * C
	addsd	%xmm2, (%r11, %rdx, 8)	# D[idx] += tmp*C

	# r8++
	addq	$1, %r8
	jmp	.Lk2_start

.Lk2_done:
	# j++
	addq	$1, %rcx
	jmp	.Lj2_start

.Lj2_done:
	# i++
	addq	$1, %rax
	jmp	.Li2_start

.Li2_done:

	# Epilogue
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size mm2, .-mm2
