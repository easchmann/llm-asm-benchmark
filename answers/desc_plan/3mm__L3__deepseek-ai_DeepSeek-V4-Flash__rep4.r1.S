	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save pointer arguments to stack slots
	movq	%r9, -8(%rbp)       # E
	movq	16(%rbp), %rax
	movq	%rax, -16(%rbp)     # A
	movq	24(%rbp), %rax
	movq	%rax, -24(%rbp)     # B
	movq	32(%rbp), %rax
	movq	%rax, -32(%rbp)     # F
	movq	40(%rbp), %rax
	movq	%rax, -40(%rbp)     # C
	movq	48(%rbp), %rax
	movq	%rax, -48(%rbp)     # D
	movq	56(%rbp), %rax
	movq	%rax, -56(%rbp)     # G

	# Save size parameters in callee-saved regs
	movq	%rdi, %rbx          # ni
	movq	%rsi, %r12          # nj
	movq	%rdx, %r13          # nk
	movq	%rcx, %r14          # nl
	movq	%r8,  %r15          # nm

	#-------------------------------------------------------
	# Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
	#-------------------------------------------------------
	movq	-16(%rbp), %rsi     # A
	movq	-24(%rbp), %rdx     # B
	movq	-8(%rbp),  %rdi     # E

	xorq	%rax, %rax          # i = 0
.L_phase1_outer:
	cmpq	%rbx, %rax
	jge	.L_phase1_end

	# j_block = 0 .. nj-4 step 4
	xorq	%rcx, %rcx          # j_block
	movq	%r12, %r8
	subq	$3, %r8             # nj-3
	jle	.L_phase1_tail
	andq	$-4, %r8            # floor((nj-3)/4)*4
	je	.L_phase1_tail

.L_phase1_jloop:
	# Initialize accumulator ymm0 = 0
	vxorpd	%ymm0, %ymm0, %ymm0

	# k loop
	xorq	%r9, %r9            # k = 0
.L_phase1_kloop:
	# a = A[i*nk + k]
	imulq	%r13, %rax, %r10
	addq	%r9, %r10
	leaq	(%rsi,%r10,8), %r10
	vmovsd	(%r10), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# load B[k*nj + j_block .. +3]
	imulq	%r12, %r9, %r10
	addq	%rcx, %r10
	leaq	(%rdx,%r10,8), %r10
	vmovupd	(%r10), %ymm2

	# accumulate: ymm0 += ymm1 * ymm2
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	incq	%r9
	cmpq	%r13, %r9
	jl	.L_phase1_kloop

	# store to E[i*nj + j_block .. +3]
	imulq	%r12, %rax, %r10
	addq	%rcx, %r10
	leaq	(%rdi,%r10,8), %r10
	vmovupd	%ymm0, (%r10)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jl	.L_phase1_jloop

.L_phase1_tail:
	# scalar tail for remaining columns
	cmpq	%r12, %rcx
	jge	.L_phase1_next_i

.L_phase1_tail_loop:
	# dot product for column rcx
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%r9, %r9
.L_phase1_tail_k:
	imulq	%r13, %rax, %r10
	addq	%r9, %r10
	vmovsd	(%rsi,%r10,8), %xmm1
	imulq	%r12, %r9, %r10
	addq	%rcx, %r10
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	incq	%r9
	cmpq	%r13, %r9
	jl	.L_phase1_tail_k
	imulq	%r12, %rax, %r10
	addq	%rcx, %r10
	vmovsd	%xmm0, (%rdi,%r10,8)
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.L_phase1_tail_loop

.L_phase1_next_i:
	incq	%rax
	jmp	.L_phase1_outer
.L_phase1_end:

	#-------------------------------------------------------
	# Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
	#-------------------------------------------------------
	movq	-40(%rbp), %rsi     # C
	movq	-48(%rbp), %rdx     # D
	movq	-32(%rbp), %rdi     # F

	xorq	%rax, %rax          # i = 0
.L_phase2_outer:
	cmpq	%r12, %rax
	jge	.L_phase2_end

	# j_block = 0 .. nl-4 step 4
	xorq	%rcx, %rcx
	movq	%r14, %r8
	subq	$3, %r8
	jle	.L_phase2_tail
	andq	$-4, %r8
	je	.L_phase2_tail

.L_phase2_jloop:
	vxorpd	%ymm0, %ymm0, %ymm0

	xorq	%r9, %r9            # k = 0
.L_phase2_kloop:
	# C[i*nm + k]
	imulq	%r15, %rax, %r10
	addq	%r9, %r10
	vmovsd	(%rsi,%r10,8), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# D[k*nl + j_block .. +3]
	imulq	%r14, %r9, %r10
	addq	%rcx, %r10
	vmovupd	(%rdx,%r10,8), %ymm2

	# accumulate
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	incq	%r9
	cmpq	%r15, %r9
	jl	.L_phase2_kloop

	# store F[i*nl + j_block .. +3]
	imulq	%r14, %rax, %r10
	addq	%rcx, %r10
	vmovupd	%ymm0, (%rdi,%r10,8)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jl	.L_phase2_jloop

.L_phase2_tail:
	cmpq	%r14, %rcx
	jge	.L_phase2_next_i
.L_phase2_tail_loop:
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%r9, %r9
.L_phase2_tail_k:
	imulq	%r15, %rax, %r10
	addq	%r9, %r10
	vmovsd	(%rsi,%r10,8), %xmm1
	imulq	%r14, %r9, %r10
	addq	%rcx, %r10
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	incq	%r9
	cmpq	%r15, %r9
	jl	.L_phase2_tail_k
	imulq	%r14, %rax, %r10
	addq	%rcx, %r10
	vmovsd	%xmm0, (%rdi,%r10,8)
	incq	%rcx
	cmpq	%r14, %rcx
	jl	.L_phase2_tail_loop

.L_phase2_next_i:
	incq	%rax
	jmp	.L_phase2_outer
.L_phase2_end:

	#-------------------------------------------------------
	# Phase 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
	#-------------------------------------------------------
	movq	-8(%rbp),  %rsi     # E
	movq	-32(%rbp), %rdx     # F
	movq	-56(%rbp), %rdi     # G

	xorq	%rax, %rax          # i = 0
.L_phase3_outer:
	cmpq	%rbx, %rax
	jge	.L_phase3_end

	xorq	%rcx, %rcx          # j_block
	movq	%r14, %r8
	subq	$3, %r8
	jle	.L_phase3_tail
	andq	$-4, %r8
	je	.L_phase3_tail

.L_phase3_jloop:
	vxorpd	%ymm0, %ymm0, %ymm0

	xorq	%r9, %r9            # k = 0
.L_phase3_kloop:
	# E[i*nj + k]
	imulq	%r12, %rax, %r10
	addq	%r9, %r10
	vmovsd	(%rsi,%r10,8), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# F[k*nl + j_block .. +3]
	imulq	%r14, %r9, %r10
	addq	%rcx, %r10
	vmovupd	(%rdx,%r10,8), %ymm2

	# accumulate
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	incq	%r9
	cmpq	%r12, %r9
	jl	.L_phase3_kloop

	# store G[i*nl + j_block .. +3]
	imulq	%r14, %rax, %r10
	addq	%rcx, %r10
	vmovupd	%ymm0, (%rdi,%r10,8)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jl	.L_phase3_jloop

.L_phase3_tail:
	cmpq	%r14, %rcx
	jge	.L_phase3_next_i
.L_phase3_tail_loop:
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%r9, %r9
.L_phase3_tail_k:
	imulq	%r12, %rax, %r10
	addq	%r9, %r10
	vmovsd	(%rsi,%r10,8), %xmm1
	imulq	%r14, %r9, %r10
	addq	%rcx, %r10
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	incq	%r9
	cmpq	%r12, %r9
	jl	.L_phase3_tail_k
	imulq	%r14, %rax, %r10
	addq	%rcx, %r10
	vmovsd	%xmm0, (%rdi,%r10,8)
	incq	%rcx
	cmpq	%r14, %rcx
	jl	.L_phase3_tail_loop

.L_phase3_next_i:
	incq	%rax
	jmp	.L_phase3_outer
.L_phase3_end:

	# Restore callee-saved regs and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3
