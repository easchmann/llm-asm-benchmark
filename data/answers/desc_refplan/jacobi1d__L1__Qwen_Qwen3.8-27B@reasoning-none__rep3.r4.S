	.text
	.globl jacobi1d
	.type jacobi1d, @function

	.section .rodata
.LC_const_3:
	.long	0x40080000	# 3.0
	.size .LC_const_3, 4

	.section .text

jacobi1d:
	# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

	# Registers:
	# rdi   = 2 * tsteps (half-steps counter)
	# rsi   = n (original, kept for scalar loop bound)
	# rdx   = src pointer
	# rcx   = dst pointer
	# r13   = vec_end (exclusive upper bound for vector loop)
	# r14   = n-1 (exclusive upper bound for interior index i)
	# r15   = loop index i
	# rax   = address base (temp)
	# ymm0, ymm1, ymm3 = temporaries
	# ymm2  = 3.0 broadcast

	# r14 = n - 1 (exclusive upper bound for interior index i)
	movq	r14, rsi
	decq	r14

	# r13 = 1 + ((n-2) & ~3)  i.e., 1 + ((n-2)/4)*4
	movq	r13, rsi
	decq	r13			# r13 = n - 2
	andq	r13, -4		# ((n-2)/4)*4
	addq	r13, 1		# +1

	# Load 3.0 into ymm2
	vmovss	ymm2, .LC_const_3(%rip)
	vbroadcastss	ymm2, ymm2

	# Outer loop: 2 * tsteps half-steps
	salq	rdi, 1

.Lhalf_loop:
	testq	rdi, rdi
	jle	.Ldone

	# rdx = src, rcx = dst

	# --- Vector part: i from 1 to r13-1, step 4 ---
	movl	%$1, %r15d
.Lvec_loop:
	cmpl	%r13d, %r15d
	jge	.Lvec_done

	# r15 = i
	# addresses: src + 8*i - 8, src + 8*i, src + 8*i + 8
	# dst + 8*i
	leaq	8(%rdx,%r15,8), %rax	# rax = src + 8*i
	# src[i-1..i+2] at rax - 8
	vmovupd	-8(%rax), %ymm0
	# src[i..i+3]   at rax
	vmovupd	(%rax), %ymm1
	# src[i+1..i+4] at rax + 8
	vmovupd	8(%rax), %ymm3

	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0

	vmovupd	%ymm0, (%rcx,%r15,8)

	addl	$4, %r15d
	jmp	.Lvec_loop

.Lvec_done:
	# --- Scalar part: i from r13 to r14-1 ---
	movq	%r13, %r15
.Lscal_loop:
	cmpq	%r14, %r15
	jge	.Lscal_done

	# i = r15
	leaq	8(%rdx,%r15,8), %rax	# rax = src + 8*i
	vmovsd	-8(%rax), %xmm0		# src[i-1]
	vmovsd	(%rax), %xmm1		# src[i]
	vmovsd	8(%rax), %xmm2		# src[i+1]

	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	.LC_const_3(%rip), %xmm0, %xmm0

	vmovsd	%xmm0, (%rcx,%r15,8)

	incq	%r15
	jmp	.Lscal_loop

.Lscal_done:
	# Swap src and dst
	xchgl	%edx, %cx
	movl	%ecx, %edx	# ensure full 64-bit swap
	# Actually xchgl only swaps lower 32 bits; let's do it properly
	# Redo: we need to swap rdx and rcx fully
	# Use a temp register
	movq	%rdx, %r11
	movq	%rcx, %rdx
	movq	%r11, %rcx

	decq	%rdi
	jmp	.Lhalf_loop

.Ldone:
	vzeroupper
	ret

	.size jacobi1d, .-jacobi1d
