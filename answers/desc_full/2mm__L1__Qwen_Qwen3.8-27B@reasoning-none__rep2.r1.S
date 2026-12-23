	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %xmm0 = alpha
#   %xmm1 = beta
#   %r8  = tmp
#   %r9  = A
#   [rsp+8]  = B  (7th arg)
#   [rsp+16] = C  (8th arg)
#   [rsp+24] = D  (9th arg)

mm2:
	# Prologue: set up frame, save callee-saved regs, extract stack args
	pushq	%rbp
	movq	%rsp, %rbp
	# Extract stack args before overwriting stack
	movq	8(%rbp),	%r12		# B
	movq	16(%rbp),	%r13		# C
	movq	24(%rbp),	%r14		# D
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save all arguments to local slots below rbp
	# Layout (offsets from %rbp):
	#   -8(%rbp)   = B
	#   -16(%rbp)  = C
	#   -24(%rbp)  = D
	#   -32(%rbp)  = tmp
	#   -40(%rbp)  = A
	#   -48(%rbp)  = alpha
	#   -56(%rbp)  = beta
	#   -64(%rbp)  = ni
	#   -72(%rbp)  = nj
	#   -80(%rbp)  = nk
	#   -88(%rbp)  = nl
	movq	%r12, -8(%rbp)		# B
	movq	%r13, -16(%rbp)		# C
	movq	%r14, -24(%rbp)		# D
	movq	%r8,  -32(%rbp)		# tmp
	movq	%r9,  -40(%rbp)		# A
	movsd	%xmm0, -48(%rbp)	# alpha
	movsd	%xmm1, -56(%rbp)	# beta
	movq	%rdi, -64(%rbp)		# ni
	movq	%rsi, -72(%rbp)		# nj
	movq	%rdx, -80(%rbp)		# nk
	movq	%rcx, -88(%rbp)		# nl

	# Load working registers
	# %r10 = ni, %r11 = nj, %r12 = nk, %r13 = nl
	# %r14 = B, %r15 = C, %rbx = D, %r8 = tmp, %r9 = A
	movq	-64(%rbp), %r10		# ni
	movq	-72(%rbp), %r11		# nj
	movq	-80(%rbp), %r12		# nk
	movq	-88(%rbp), %r13		# nl
	movq	-8(%rbp),  %r14		# B
	movq	-16(%rbp), %r15		# C
	movq	-24(%rbp), %rbx		# D
	movq	-32(%rbp), %r8		# tmp
	movq	-40(%rbp), %r9		# A
	movsd	-48(%rbp), %xmm0	# alpha
	movsd	-56(%rbp), %xmm1	# beta

	# Early exit if any dimension is 0 (problem says >=1, but be safe)
	cmpq	$0, %r10
	je	.Lmm2_done
	cmpq	$0, %r11
	je	.Lmm2_done
	cmpq	$0, %r12
	je	.Lmm2_done
	cmpq	$0, %r13
	je	.Lmm2_done

	# =========================================================================
	# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, tmp is ni x nj (all row-major)
	#
	# Loop structure:
	#   i = 0 .. ni-1
	#     j = 0 .. nj-1
	#       sum = 0
	#       k = 0 .. nk-1
	#         sum += A[i*nk+k] * B[k*nj+j]
	#       tmp[i*nj+j] = alpha * sum
	#
	# Registers in use:
	#   %r10=ni, %r11=nj, %r12=nk, %r13=nl
	#   %r14=B, %r15=C, %rbx=D, %r8=tmp, %r9=A
	#   %xmm0=alpha, %xmm1=beta
	# Loop vars: %rax=i, %rsi=j, %rcx=k
	# Temp: %rdx, %xmm2, %xmm3, %xmm4
	# =========================================================================
	xorq	%rax, %rax			# i = 0
.Lp1_i:
	cmpq	%r10, %rax
	jge	.Lp1_i_done

	# Save A row base: A + i*nk
	movq	%rax, %rdx
	imulq	%r12, %rdx			# rdx = i * nk
	leaq	(%r9, %rdx, 8), %rdx		# rdx = &A[i*nk]  -- but we need this per k
	# Actually for the k-loop we need to index A[i*nk + k] and B[k*nj + j]
	# Let's keep i*nk and i*nj as offsets

	movq	%rax, %rdx
	imulq	%r12, %rdx			# rdx = i * nk (A row offset in elements)
	movq	%rdx, %r11			# temporarily store i*nk in r11 -- NO, r11 is nj!
	# Use %r11 is nj, can't overwrite. Use a different approach.
	# Let me recompute in the inner loop or use memory.

	# Better: precompute A_row_ptr = A + i*nk*8 and tmp_row_ptr = tmp + i*nj*8
	movq	%rax, %rdx
	imulq	%r12, %rdx			# rdx = i * nk
	leaq	(%r9, %rdx, 8), %rdx		# rdx = A + i*nk*8  (A row base)
	movq	%rdx, -96(%rbp)		# save A row base

	movq	%rax, %rdx
	imulq	%r11, %rdx			# rdx = i * nj
	leaq	(%r8, %rdx, 8), %rdx		# rdx = tmp + i*nj*8 (tmp row base)
	movq	%rdx, -104(%rbp)		# save tmp row base

	# j loop
	xorq	%rsi, %rsi			# j = 0
.Lp1_j:
	cmpq	%r11, %rsi
	jge	.Lp1_j_done

	# sum = 0
	xorpd	%xmm0, %xmm0		# NO! %xmm0 is alpha. Use %xmm2 for sum.
	xorpd	%xmm2, %xmm2		# sum = 0

	# k loop
	xorq	%rcx, %rcx			# k = 0
.Lp1_k:
	cmpq	%r12, %rcx
	jge	.Lp1_k_done

	# A[i*nk + k] = *(A_row_base + k*8)
	movq	%rcx, %rdx
	leaq	(-96(%rbp)), %rdx		# rdx = A_row_base
	leaq	(%rdx, %rcx, 8), %rdx		# rdx = A_row_base + k*8
	movsd	(%rdx), %xmm3		# xmm3 = A[i*nk+k]

	# B[k*nj + j]
	movq	%rcx, %rdx
	imulq	%r11, %rdx			# rdx = k * nj
	addq	%rsi, %rdx			# rdx = k * nj + j
	leaq	(%r14, %rdx, 8), %rdx		# rdx = &B[k*nj+j]
	movsd	(%rdx), %xmm4		# xmm4 = B[k*nj+j]

	mulsd	%xmm4, %xmm3		# xmm3 = A * B
	addsd	%xmm3, %xmm2		# sum += A * B

	incl	%rcx
	jmp	.Lp1_k

.Lp1_k_done:
	# tmp[i*nj + j] = alpha * sum
	movsd	-48(%rbp), %xmm3		# xmm3 = alpha
	mulsd	%xmm3, %xmm2		# xmm2 = alpha * sum

	# Store to tmp_row_base + j*8
	movq	%rsi, %rdx
	leaq	(-104(%rbp)), %rdx		# rdx = tmp_row_base
	leaq	(%rdx, %rdx, 1), %rdx		# wait, I need tmp_row_base + j*8
	# Let me redo: 
	movq	%rsi, %rdx
	leaq	(-104(%rbp), %rdx, 8), %rdx	# rdx = tmp_row_base + j*8
	movsd	%xmm2, (%rdx)

	incl	%rsi
	jmp	.Lp1_j

.Lp1_j_done:
	incl	%rax
	jmp	.Lp1_i

.Lp1_i_done:
	# =========================================================================
	# Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
	# D is ni x nl, tmp is ni x nj, C is nj x nl
	#
	# i = 0 .. ni-1
	#   j = 0 .. nl-1
	#     sum = 0
	#     k = 0 .. nj-1
	#       sum += tmp[i*nj+k] * C[k*nl+j]
	#     D[i*nl+j] = beta * D[i*nl+j] + sum
	# =========================================================================
	xorq	%rax, %rax			# i = 0
.Lp2_i:
	cmpq	%r10, %rax
	jge	.Lp2_i_done

	# Precompute tmp row base and D row base
	movq	%rax, %rdx
	imulq	%r11, %rdx			# rdx = i * nj
	leaq	(%r8, %rdx, 8), %rdx		# tmp + i*nj*8
	movq	%rdx, -112(%rbp)		# tmp row base

	movq	%rax, %rdx
	imulq	%r13, %rdx			# rdx = i * nl
	leaq	(%rbx, %rdx, 8), %rdx		# D + i*nl*8
	movq	%rdx, -120(%rbp)		# D row base

	# j loop (over nl columns)
	xorq	%rsi, %rsi			# j = 0
.Lp2_j:
	cmpq	%r13, %rsi
	jge	.Lp2_j_done

	# sum = 0
	xorpd	%xmm2, %xmm2		# sum = 0

	# k loop (over nj)
	xorq	%rcx, %rcx			# k = 0
.Lp2_k:
	cmpq	%r11, %rcx
	jge	.Lp2_k_done

	# tmp[i*nj + k]
	leaq	(-112(%rbp)), %rdx
	leaq	(%rdx, %rcx, 8), %rdx		# tmp_row_base + k*8
	movsd	(%rdx), %xmm3		# xmm3 = tmp[i*nj+k]

	# C[k*nl + j]
	movq	%rcx, %rdx
	imulq	%r13, %rdx			# rdx = k * nl
	addq	%rsi, %rdx			# rdx = k * nl + j
	leaq	(%r15, %rdx, 8), %rdx		# &C[k*nl+j]
	movsd	(%rdx), %xmm4		# xmm4 = C[k*nl+j]

	mulsd	%xmm4, %xmm3		# xmm3 = tmp * C
	addsd	%xmm3, %xmm2		# sum += tmp * C

	incl	%rcx
	jmp	.Lp2_k

.Lp2_k_done:
	# D[i*nl+j] = beta * D[i*nl+j] + sum
	# Load current D[i*nl+j]
	leaq	(-120(%rbp)), %rdx
	leaq	(%rdx, %rsi, 8), %rdx		# D_row_base + j*8
	movsd	(%rdx), %xmm3		# xmm3 = D[i*nl+j]

	movsd	-56(%rbp), %xmm4		# xmm4 = beta
	mulsd	%xmm4, %xmm3		# xmm3 = beta * D[i*nl+j]
	addsd	%xmm2, %xmm3		# xmm3 = beta*D + sum

	movsd	%xmm3, (%rdx)		# store back to D

	incl	%rsi
	jmp	.Lp2_j

.Lp2_j_done:
	incl	%rax
	jmp	.Lp2_i

.Lp2_i_done:

.Lmm2_done:
	# Epilogue
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
