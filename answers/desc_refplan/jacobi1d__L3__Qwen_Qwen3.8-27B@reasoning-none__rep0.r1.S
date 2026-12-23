	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
.Lconst_3:
	.long	0x4008000000000000          # 3.0 as a 64-bit double, stored as .quad? Let's use .quad
# Actually, let's use .quad for correctness
	.quad	0x4008000000000000          # 3.0 in double precision

	.text
jacobi1d:
	# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
	# We'll do 2*tsteps half-steps, swapping src/dst each time.

	movq	%rdi, %r12            # r12 = total half-steps = 2 * tsteps
	# Actually, let's just use rdi as the loop counter for half-steps
	# But we need to double it first.
	shlq	$1, %rdi              # rdi = 2 * tsteps (number of half-steps)

	movq	%rsi, %r13            # r13 = n
	leaq	-1(%rsi), %r9         # r9 = n - 1 (last interior index)
	# Compute end of vector part:
	# Interior elements: indices 1 to n-2, count = n-2
	# Vector processes 4 at a time starting from index 1.
	# We can vector-iterate as long as we have at least 4 interior elements
	# and the current index i satisfies i + 3 <= n-2, i.e., i <= n-5.
	# So vector loop: i from 1 while i < n-4 (i.e., i <= n-5)
	# Let's compute: if n-2 < 4, i.e., n < 6, then no vector iterations.
	# Otherwise, vector end (exclusive) = 1 + ((n-2 - 1) & ~3) ? 
	# Actually, let's think: interior count = n-2.
	# Number of full vector iterations = (n-2) / 4 (floor) if we start at 1.
	# But we need indices i, i+1, i+2, i+3 all to be interior, i.e., <= n-2.
	# So i + 3 <= n-2 => i <= n-5.
	# So the last vector iteration starts at i = largest value such that i <= n-5 and i ≡ 1 (mod 4)? 
	# No, i starts at 1 and increments by 4. So i values: 1, 5, 9, ...
	# We need i <= n-5. So the loop runs while i < n-4.
	# Let r8 = n-4. Vector loop: while rax < r8.

	# But wait, the plan said: r8 = 1 + ((n - 2) & -4)
	# Let's verify: if n=6, interior count=4. 1 + ((4) & -4) = 1+4 = 5. 
	# Vector loop: i=1, check 1 < 5, yes. Process i=1..4. Then i=5, check 5<5, no. Good.
	# If n=7, interior count=5. 1 + ((5) & -4) = 1+4 = 5. 
	# Vector loop: i=1, 1<5, process 1..4. i=5, 5<5 no. Then scalar for i=5. Good.
	# If n=5, interior count=3. 1 + ((3) & -4) = 1+0 = 1. 
	# Vector loop: i=1, 1<1 no. Good, no vector iterations.
	# So r8 = 1 + ((n-2) & -4) is the correct exclusive end.

	movq	%rsi, %r8
	leaq	-2(%r8), %r8          # r8 = n - 2
	andq	$-4, %r8               # r8 = (n-2) & -4
	leaq	1(%r8), %r8            # r8 = 1 + ((n-2) & -4)

	# Broadcast 3.0 into ymm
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
	leaq	(%rdx,%rax,8), %r10      # &src[i]
	vmovupd	ymm3, (%r10)
	leaq	8(%rdx,%rax,8), %r10     # &src[i+1]
	vmovupd	ymm4, (%r10)

	vaddpd	ymm1, ymm3, ymm1
	vaddpd	ymm1, ymm4, ymm1
	vdivpd	ymm1, ymm2, ymm1

	# Store to dst[i..i+3]
	leaq	(%rcx,%rax,8), %r10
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
	leaq	(%rdx,%rax,8), %r10
	vmovsd	xmm3, (%r10)
	vaddsd	xmm1, xmm3, xmm1
	leaq	8(%rdx,%rax,8), %r10
	vmovsd	xmm3, (%r10)
	vaddsd	xmm1, xmm3, xmm1
	vdivsd	xmm1, .Lconst_3(%rip), xmm1

	leaq	(%rcx,%rax,8), %r10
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
