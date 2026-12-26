	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 8
.Lconst_3:
	.quad	0x4008000000000000          # 3.0 in double precision
	.long	0x4008000000000000          # padding not needed, but ensure alignment

	.text
jacobi1d:
	# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
	# We'll do 2*tsteps half-steps, swapping src/dst each time.

	shlq	$1, %rdi              # rdi = 2 * tsteps (number of half-steps)

	leaq	-1(%rsi), %r9         # r9 = n - 1 (last interior index)

	# Compute end of vector part:
	# r8 = 1 + ((n - 2) & -4)
	leaq	-2(%rsi), %r8          # r8 = n - 2
	andq	$-4, %r8               # r8 = (n-2) & -4
	leaq	1(%r8), %r8            # r8 = 1 + ((n-2) & -4)

	# Broadcast 3.0 into ymm2
	vbroadcastsd	ymm2, .Lconst_3(%rip)

	# rdx = src (A), rcx = dst (B)
	# rdi = number of half-steps remaining

.Lhalfstep_loop:
	cmpq	$0, %rdi
	je	.Ldone

	# rax = current index, start at 1
	movq	$1, %rax

	# Vector part
	cmpq	%r8, %rax
	jae	.Lscalar_start

.Lvec_loop:
	# Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
	leaq	-8(%rdx,%rax,8), %r10   # &src[i-1]
	vmovupd	ymm1, (%r10)
	leaq	0(%rdx,%rax,8), %r10      # &src[i]
	vmovupd	ymm3, (%r10)
	leaq	8(%rdx,%rax,8), %r10     # &src[i+1]
	vmovupd	ymm4, (%r10)

	vaddpd	ymm1, ymm3, ymm1
	vaddpd	ymm1, ymm4, ymm1
	vdivpd	ymm1, ymm2, ymm1

	# Store to dst[i..i+3]
	leaq	0(%rcx,%rax,8), %r10
	vmovupd	(%r10), ymm1

	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvec_loop

.Lscalar_start:
	cmpq	%r9, %rax
	jae	.Lend_sweep

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	leaq	-8(%rdx,%rax,8), %r10
	vmovsd	xmm1, (%r10)
	leaq	0(%rdx,%rax,8), %r10
	vmovsd	xmm3, (%r10)
	vaddsd	xmm1, xmm3, xmm1
	leaq	8(%rdx,%rax,8), %r10
	vmovsd	xmm3, (%r10)
	vaddsd	xmm1, xmm3, xmm1
	vdivsd	xmm1, .Lconst_3(%rip), xmm1

	leaq	0(%rcx,%rax,8), %r10
	vmovsd	(%r10), xmm1

	addq	$1, %rax
	cmpq	%r9, %rax
	jb	.Lscalar_loop

.Lend_sweep:
	# Swap src and dst
	xchgq	%rdx, %rcx

	# Decrement half-step counter
	decq	%rdi
	jmp	.Lhalfstep_loop

.Ldone:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d
