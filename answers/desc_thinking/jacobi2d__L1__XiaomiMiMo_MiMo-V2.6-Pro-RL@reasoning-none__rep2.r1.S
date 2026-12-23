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
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx              # rbx = tsteps
	movq	%rsi, %r12              # r12 = n
	movq	%rdx, %r13              # r13 = A
	movq	%rcx, %r14              # r14 = B

	cmpq	$1, %rbx
	jl	.Lexit
	cmpq	$3, %r12
	jl	.Lexit

	# constant 0.2 in ymm0 (4 doubles) and xmm0 (2 doubles)
	movabsq	$0x3FC999999999999A, %rax
	movq	%rax, %xmm0
	movddup	%xmm0, %xmm0            # xmm0 = [0.2, 0.2]
	vinsertf128	$1, %xmm0, %ymm0, %ymm0  # ymm0 = 4x 0.2
	movq	%r12, %r15
	shlq	$3, %r15                # r15 = 8n (row stride bytes)

	# precompute n-2 in r8
	movq	%r12, %r8
	subq	$2, %r8                 # r8 = n-2  (# interior cols, also # interior rows)

.Ltstep:
	# ---------- PASS 1: B <- jacobi(A) ----------
	movq	$1, %r9                  # i = 1
.L1_i:
	# pointers to rows i-1, i, i+1 of A and row i of B
	movq	%r9, %rax
	imulq	%r12, %rax              # rax = i*n  (element index)
	leaq	(%r13,%rax,8), %rsi     # rsi = &A[i][0]
	leaq	(%r14,%rax,8), %rdi     # rdi = &B[i][0]
	leaq	(%rsi,%r15), %rdx       # rdx = &A[i+1][0]
	movq	%rdx, %r11
	subq	%r15, %r11
	subq	%r15, %r11              # r11 = &A[i-1][0]

	addq	$8, %rsi                # &A[i][1]
	addq	$8, %rdi                # &B[i][1]
	addq	$8, %rdx                # &A[i+1][1]
	addq	$8, %r11                # &A[i-1][1]

	xorl	%ecx, %ecx              # byte offset along rows
	movl	%r8d, %esi		# (counter replaced; see below)
	# use r8 as the counter n-2 -> we copy it into a scratch
	movq	%r8, %rax               # remaining columns counter

	# AVX path (4 cols at a time) -- falls back to SSE2 (2 cols) then scalar
.L1_j_vec4:
	cmpq	$4, %rax
	jl	.L1_j_vec2

	vmovupd	(%r11,%rcx), %ymm2       # top:    j..j+3
	vaddpd	(%rdx,%rcx), %ymm2, %ymm2  # + bottom
	vaddpd	(%rsi,%rcx), %ymm2, %ymm2  # + center
	vmovupd	-8(%rsi,%rcx), %ymm3       # left:   j-1..j+2
	vaddpd	8(%rsi,%rcx), %ymm3, %ymm3  # + right
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rcx)

	addq	$32, %rcx
	subq	$4, %rax
	jmp	.L1_j_vec4

.L1_j_vec2:
	cmpq	$2, %rax
	jl	.L1_j_scalar

	movupd	(%rsi,%rcx), %xmm4      # center j, j+1
	movupd	-8(%rsi,%rcx), %xmm5    # left   j-1, j
	movupd	8(%rsi,%rcx), %xmm6     # right  j+1, j+2
	addpd	%xmm5, %xmm6
	addpd	%xmm4, %xmm6
	addpd	(%r11,%rcx), %xmm6
	addpd	(%rdx,%rcx), %xmm6
	mulpd	%xmm0, %xmm6
	movupd	%xmm6, (%rdi,%rcx)

	addq	$16, %rcx
	subq	$2, %rax
	jmp	.L1_j_vec2

.L1_j_scalar:
	testq	%rax, %rax
	jle	.L1_i_end

	movsd	(%rsi,%rcx), %xmm7
	movsd	-8(%rsi,%rcx), %xmm8
	addsd	8(%rsi,%rcx), %xmm8
	addsd	%xmm7, %xmm8
	addsd	(%r11,%rcx), %xmm8
	addsd	(%rdx,%rcx), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, (%rdi,%rcx)

.L1_i_end:
	incq	%r9
	cmpq	%r9, %r8                # loop while i <= n-2  (r8 = n-2)
	jge	.L1_i

	# ---------- PASS 2: A <- jacobi(B) ----------
	movq	$1, %r9
.L2_i:
	movq	%r9, %rax
	imulq	%r12, %rax
	leaq	(%r14,%rax,8), %rsi     # rsi = &B[i][0]
	leaq	(%r13,%rax,8), %rdi     # rdi = &A[i][0]
	leaq	(%rsi,%r15), %rdx       # rdx = &B[i+1][0]
	movq	%rdx, %r11
	subq	%r15, %r11
	subq	%r15, %r11              # r11 = &B[i-1][0]

	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r11

	xorl	%ecx, %ecx
	movq	%r8, %rax

.L2_j_vec4:
	cmpq	$4, %rax
	jl	.L2_j_vec2

	vmovupd	(%r11,%rcx), %ymm2
	vaddpd	(%rdx,%rcx), %ymm2, %ymm2
	vaddpd	(%rsi,%rcx), %ymm2, %ymm2
	vmovupd	-8(%rsi,%rcx), %ymm3
	vaddpd	8(%rsi,%rcx), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rcx)

	addq	$32, %rcx
	subq	$4, %rax
	jmp	.L2_j_vec4

.L2_j_vec2:
	cmpq	$2, %rax
	jl	.L2_j_scalar

	movupd	(%rsi,%rcx), %xmm4
	movupd	-8(%rsi,%rcx), %xmm5
	movupd	8(%rsi,%rcx), %xmm6
	addpd	%xmm5, %xmm6
	addpd	%xmm4, %xmm6
	addpd	(%r11,%rcx), %xmm6
	addpd	(%rdx,%rcx), %xmm6
	mulpd	%xmm0, %xmm6
	movupd	%xmm6, (%rdi,%rcx)

	addq	$16, %rcx
	subq	$2, %rax
	jmp	.L2_j_vec2

.L2_j_scalar:
	testq	%rax, %rax
	jle	.L2_i_end

	movsd	(%rsi,%rcx), %xmm7
	movsd	-8(%rsi,%rcx), %xmm8
	addsd	8(%rsi,%rcx), %xmm8
	addsd	%xmm7, %xmm8
	addsd	(%r11,%rcx), %xmm8
	addsd	(%rdx,%rcx), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, (%rdi,%rcx)

.L2_i_end:
	incq	%r9
	cmpq	%r9, %r8
	jge	.L2_i

	# next time step
	decq	%rbx
	jnz	.Ltstep

	vzeroupper

.Lexit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size jacobi2d, .-jacobi2d
