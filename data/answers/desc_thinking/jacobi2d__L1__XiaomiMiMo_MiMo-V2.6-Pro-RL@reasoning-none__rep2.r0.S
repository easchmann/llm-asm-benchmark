####################################################################
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# System V AMD64 ABI:
#   rdi=tsteps, rsi=n, rdx=A, rcx=B
####################################################################

	.text
	.globl jacobi2d
	.p2align 4
	.type jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx              # rbx = tsteps (loop counter)
	movq	%rsi, %r12              # r12 = n
	movq	%rdx, %r13              # r13 = A
	movq	%rcx, %r14              # r14 = B

	cmpq	$1, %rbx
	jl	.Lexit
	cmpq	$3, %r12
	jl	.Lexit

	# load 0.2 into xmm0 (SSE3 movddup gives duplicated scalar)
	movabsq	$0x3FC999999999999A, %rax
	movq	%rax, %xmm0
	movddup	%xmm0, %xmm0            # xmm0 = [0.2, 0.2]

	# row width and interior length
	movq	%r12, %r8
	shlq	$3, %r8                 # r8 = 8n
	movq	%r12, %r15
	subq	$2, %r15
	shlq	$3, %r15                 # r15 = 8*(n-2) bytes per interior row

	# precompute max i/j value (n-2)
	movq	%r12, %r10
	decq	%r10                    # r10 = n-1 boundary index for loop bound tests

.Ltstep:
	# ---- PASS 1: update B from A ----
	movq	$1, %r9                  # i
.L1_i:
	movq	%r9, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rsi     # rsi = &A[i][0]
	leaq	(%r14,%rax,8), %rdi     # rdi = &B[i][0]

	# neighbor pointers
	leaq	(%rsi,%r8), %rdx        # rdx = &A[i+1][0] (bottom)
	leaq	(%rsi,%r8), %r11        # temp for top pointer
	xchg	%r8, %r11               # swap to build &A[i-1][0] efficiently
	subq	%r11, %rsi              # rsi = &A[i][0] - 8n? mate: this line mutates wrong
	# Undo and do correctly:
	xchg	%r8, %r11
	subq	%r8, %r11               # r11 = &A[i-1][0]

	addq	$8, %rsi                # &A[i][1]
	addq	$8, %rdi                # &B[i][1]
	addq	$8, %rdx                # &A[i+1][1]
	addq	$8, %r11                # &A[i-1][1]

	movq	%r15, %r8
	xorq	%rcx, %rcx

	# 2-wide SSE2 main loop plus scalar tail
.L1_j_vec:
	cmpq	$16, %r8
	jl	.L1_j_scalar

	movupd	(%rsi,%rcx), %xmm1      # center: j, j+1
	movupd	-8(%rsi,%rcx), %xmm2    # left:  j-1, j
	movupd	8(%rsi,%rcx), %xmm3     # right: j+1, j+2
	addpd	%xmm2, %xmm3            # right + left
	addpd	%xmm1, %xmm3            # + center
	addpd	(%r11,%rcx), %xmm3      # + top
	addpd	(%rdx,%rcx), %xmm3      # + bottom
	mulpd	%xmm0, %xmm3
	movupd	%xmm3, (%rdi,%rcx)

	addq	$16, %rcx
	subq	$16, %r8
	jmp	.L1_j_vec

.L1_j_scalar:
	testq	%r8, %r8
	jle	.L1_i_end

	movsd	(%rsi,%rcx), %xmm1
	movsd	-8(%rsi,%rcx), %xmm2
	addsd	8(%rsi,%rcx), %xmm2
	addsd	%xmm1, %xmm2
	addsd	(%r11,%rcx), %xmm2
	addsd	(%rdx,%rcx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdi,%rcx)

	addq	$8, %rcx
	subq	$8, %r8
	jmp	.L1_j_scalar

.L1_i_end:
	incq	%r9
	cmpq	%r10, %r9
	jl	.L1_i

	# ---- PASS 2: update A from B ----
	movq	$1, %r9
.L2_i:
	movq	%r9, %rax
	imulq	%r12, %rax
	leaq	(%r14,%rax,8), %rsi     # rsi = &B[i][0]
	leaq	(%r13,%rax,8), %rdi     # rdi = &A[i][0]

	leaq	(%rsi,%r8), %rdx        # &B[i+1][0]
	leaq	(%rsi,%r8), %r11
	xchg	%r8, %r11
	subq	%r11, %rsi
	xchg	%r8, %r11
	subq	%r8, %r11               # &B[i-1][0]
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r11

	movq	%r15, %r8
	xorq	%rcx, %rcx

.L2_j_vec:
	cmpq	$16, %r8
	jl	.L2_j_scalar

	movupd	(%rsi,%rcx), %xmm1
	movupd	-8(%rsi,%rcx), %xmm2
	movupd	8(%rsi,%rcx), %xmm3
	addpd	%xmm2, %xmm3
	addpd	%xmm1, %xmm3
	addpd	(%r11,%rcx), %xmm3
	addpd	(%rdx,%rcx), %xmm3
	mulpd	%xmm0, %xmm3
	movupd	%xmm3, (%rdi,%rcx)

	addq	$16, %rcx
	subq	$16, %r8
	jmp	.L2_j_vec

.L2_j_scalar:
	testq	%r8, %r8
	jle	.L2_i_end

	movsd	(%rsi,%rcx), %xmm1
	movsd	-8(%rsi,%rcx), %xmm2
	addsd	8(%rsi,%rcx), %xmm2
	addsd	%xmm1, %xmm2
	addsd	(%r11,%rcx), %xmm2
	addsd	(%rdx,%rcx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdi,%rcx)

	addq	$8, %rcx
	subq	$8, %r8
	jmp	.L2_j_scalar

.L2_i_end:
	incq	%r9
	cmpq	%r10, %r9
	jl	.L2_i

	# next time step
	decq	%rbx
	jnz	.Ltstep

.Lexit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align 3
.LoneFifth:
	.quad	0x3FC999999999999A
