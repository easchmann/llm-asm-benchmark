	.globl	gemm
	.text
	.type	gemm, @function
	.p2align	4
gemm:
	.cfi_startproc
	pushq	%rbp
	.cfi_def_cfa_offset 16
	.cfi_offset %rbp, -16
	movq	%rsp, %rbp
	.cfi_def_cfa_register %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	subq	$152, %rsp
	# stack layout (each 8 bytes):
	# -8  ik  (unused)
	# -16 nk
	# -24 ni
	# -32 strideB (=8*nj)
	# -40 A_ptr (updated in inner loop)
	# -48 C_ptr (updated per i)
	# -56 iptr_A (A + i*lda)
	# -64 iptr_C (C + i*ldc)
	# -72 k_cnt_top (k unrolled counter stored)
	# -80  nj_val
	# -88  ik_step
	# -96  alpha_sq (8-byte)
	# -104 beta_sq (8-byte)

	movsd	%xmm0, %xmm12
	movsd	%xmm1, %xmm13
	movsd	%xmm12, -96(%rbp)
	movsd	%xmm13, -104(%rbp)

	movq	%rdi, %rax		# ni
	movq	%rsi, %r15		# nj
	movq	%rdx, %r14		# nk

	movq	16(%rbp), %r12		# C
	movq	24(%rbp), %r13		# A
	movq	32(%rbp), %rbx		# B

	movq	%r14, -16(%rbp)		# nk
	movq	%rax, -24(%rbp)		# ni

	# strideB = 8 * nj
	leaq	(%r15,%r15,2), %rcx	# 3*nj
	addq	%r15, %rcx		# 4*nj
	leaq	(%rcx,%rcx), %rcx	# 8*nj = strideB
	movq	%rcx, -32(%rbp)

	# strideA = 8 * nk -> in %r8
	leaq	(%r14,%r14,2), %r8
	addq	%r14, %r8
	leaq	(%r8,%r8), %r8		# 8*nk

	# Compute total A size = ni * strideA
	imulq	%r8, %rax		# rax = total A bytes
	movq	%rax, -72(%rbp)		# end of A region

	movq	%r15, -80(%rbp)		# nj

	# Loop over i
	xorq	%r9, %r9		# i counter
.L_i_loop:
	cmpq	-24(%rbp), %r9
	jge	.L_done

	# A_row = A + i * strideA ; compute i * 8 * nk -> r8 already as 8*nk
	movq	-16(%rbp), %rax		# nk
	leaq	(%rax,%rax,2), %rcx	# 3*nk
	addq	%rax, %rcx		# 4*nk
	leaq	(%rcx,%rcx), %rax	# 8*nk = strideA
	imulq	%r9, %rax		# i * strideA
	leaq	(%r13,%rax), %rsi	# A_row_ptr
	movq	%rsi, -40(%rbp)
	leaq	(%r12,%rax), %rdi
	# C_row = C + i * ldc (ldc = nj * 8 = strideB, same in our layout since strideC = 8*nj)
	imulq	%r9, %rcx		# ...
	# Recompute: strideC = 8 * nj = -32(%rbp)?
	# Actually we set -32 as 8*nj = both strideB and strideC (since B has nj cols, C has nj cols)
	movq	-32(%rbp), %rax		# strideC = 8 * nj
	imulq	%r9, %rax		# i * strideC
	leaq	(%r12,%rax), %rdi	# C_row_ptr
	movq	%rdi, -48(%rbp)

	# Loop over j
	xorq	%r10, %r10		# j counter
.L_j_loop:
	cmpq	-80(%rbp), %r10
	jge	.L_i_next

	# acc = 0
	xorpd	%xmm0, %xmm0

	# k loop
	xorq	%r11, %r11		# k counter
	movq	-16(%rbp), %r8		# nk
	movq	-40(%rbp), %rsi		# A_row_ptr + k*8
	movq	%rbx, %rdx		# B_ptr + j*8 (we'll index)

	# B_ptr_j = B + j * 8
	leaq	(%rbx,%r10,8), %rdx	# B base for column j (element k at [rdx + k*strideB])
	movq	-32(%rbp), %rcx		# strideB

.L_k_loop:
	cmpq	%r8, %r11
	jge	.L_k_end

	movsd	(%rsi,%r11,8), %xmm1
	mulsd	(%rdx,%r11,1), %xmm1	# wait, need k*strideB
	# Fix: multiply by strideB
	# Compute k * strideB
	movq	%r11, %rax
	imulq	%rcx, %rax
	movsd	(%rdx,%rax,1), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	$1, %r11
	jmp	.L_k_loop
.L_k_end:

	# C[i,j] = alpha * acc + beta * C[i,j]
	mulsd	%xmm12, %xmm0		# alpha * acc
	movq	-48(%rbp), %rdi		# C_row_ptr
	movsd	(%rdi,%r10,8), %xmm2
	mulsd	%xmm13, %xmm2		# beta * C
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%r10,8)

	addq	$1, %r10
	jmp	.L_j_loop
.L_i_next:
	addq	$1, %r9
	jmp	.L_i_loop

.L_done:
	addq	$152, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	.cfi_def_cfa %rsp, 8
	ret
	.cfi_endproc
	.size	gemm, .-gemm
