	.text
	.globl	jacobi2d
	.p2align	4, 0x90
jacobi2d:
	testq	%rdi, %rsi
	jle	.Ldone
	cmpq	$3, %rsi
	jl	.Ldone

	cmpq	$3, %rsi
	je	.Lsmall_load
	movq	%rsi, %r8
	movq	%rdi, %r9
	leaq	1(%rsi), %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %rcx  # rcx = A + 8*(n*(n+1)) == A+(n+1)*n*8 ... use separate path
.Lsmall_load:
	# fallthrough to generic
	jmp	.Lgeneric

.Lgeneric:
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	# r12 = n, r13 = A, r14 = B, r15 = tsteps
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$8, %rsp

	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%rsi, %r12
	movq	%rdi, %r15

	# xmm0 = 0.2
	movabsq	$4591870180066957722, %rax   # 0.2
	movq	%rax, %xmm0

	movq	%r13, %r8           # src ptr = A (current input)
	movq	%r14, %r9           # dst ptr = B (current output)
	movq	%r15, %r10          # tsteps counter

.Lstep:
	# do one pass: interior from *r8 to *r9
	movq	%r12, %r11          # n
	leaq	1(%r11), %rax       # n+1
	imulq	%r11, %rax          # n*(n+1)
	leaq	(%r11,%r11,2), %rbx # 3n
	imulq	%r11, %rbx          # 3n*n
	leaq	(%r8,%rbx,8), %rbp  # rbp = src base + 3n*n*8 ... unused
	# We iterate i = 1..n-2, j = 1..n-2
	xorq	%rbp, %rbp          # i = 0
.Lrow:
	incq	%rbp                # i = 1 .. n-2
	cmpq	%r11, %rbp
	jge	.Lrow_done
	# rsi = i*n
	movq	%rbp, %rsi
	imulq	%r11, %rsi
	xorq	%rdi, %rdi          # j = 0
.Lcol:
	incq	%rdi                # j = 1 .. n-2
	cmpq	%r11, %rdi
	jge	.Lrow
	# index = i*n+j
	movq	%rsi, %rax
	addq	%rdi, %rax
	# left  = src[(i)*n + (j-1)] = src[rax-1]
	# right = src[(i)*n + (j+1)] = src[rax+1]
	# up    = src[(i-1)*n + j]   = src[rax-n]
	# down  = src[(i+1)*n + j]   = src[rax+n]
	# center= src[rax]
	movsd	(%r8,%rax,8), %xmm1     # center
	addsd	-8(%r8,%rax,8), %xmm1   # left
	addsd	8(%r8,%rax,8), %xmm1    # right
	movsd	(%r8,%rax,8), %xmm2
	subsd	(%r8,%rax,8), %xmm2     # zero
	# load up
	leaq	(%rax,%r11), %rcx       # rax + n
	# actually compute up = rax - n
	movq	%rax, %rdx
	subq	%r11, %rdx
	addsd	(%r8,%rdx,8), %xmm1     # up
	# down = rax + n
	addsd	(%r8,%rcx,8), %xmm1     # down
	mulsd	%xmm0, %xmm1            # * 0.2
	movsd	%xmm1, (%r9,%rax,8)
	jmp	.Lcol

.Lrow_done:
	# swap r8 and r9 (src <-> dst)
	movq	%r8, %rax
	movq	%r9, %r8
	movq	%rax, %r9

	decq	%r10
	jnz	.Lstep

	addq	$8, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
.Ldone:
	ret
