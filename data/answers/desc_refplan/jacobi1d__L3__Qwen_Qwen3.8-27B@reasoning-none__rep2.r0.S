	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 8
.Ldiv3:
	.long	0x3F0921FB54442D18, 0x3F0921FB54442D18

	.text
	jacobi1d:
	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	/* Set up: rdi = 2*tsteps (number of half-steps) */
	shlq	$1, %rdi

	/* Compute r9 = n - 1 (end of interior, exclusive end for scalar loop) */
	leaq	-1(%rsi), %r9

	/* Compute r8 = 1 + ((n - 2) & -4): end index for vector part */
	/* n-2 */
	movq	%rsi, %r8
	leaq	-2(%r8), %r8
	/* align down to multiple of 4 */
	andq	$-4, %r8
	/* add 1 */
	leaq	1(%r8), %r8

	/* Load 3.0 broadcast into ymm2 */
	vmovupd	.Ldiv3(%rip), %ymm2
	vbroadcastss	.Ldiv3(%rip), %xmm2  /* Actually need to broadcast the full double? Let's use vpermilpd or just load 4 copies */
	/* Actually, .Ldiv3 has two copies of the same 64-bit pattern. Let's reload properly. */
	/* The data at .Ldiv3 is two 64-bit doubles, both equal to 3.0. 
	   We need all four lanes to be 3.0. 
	   Let's redefine the constant as 4 copies of 3.0 or use vinsertf128. */
	/* Simpler: use vpermilpd with a mask to replicate the lower double. */
	/* Actually, the existing .Ldiv3 has two 64-bit values of 3.0. 
	   So ymm2 after vmovupd will have [3.0, 3.0, 3.0, 3.0] if we define it right. */
	/* Let me re-examine: .long 0x3F0921FB54442D18 is the bit pattern for 3.0 as a double.
	   Two .longs make one .quad = one double = 3.0.
	   So .Ldiv3 is two .quad values, each 3.0.
	   vmovupd loads 16 bytes = 2 doubles = [3.0, 3.0].
	   To get 4 copies, I need to broadcast. */
	/* Let's use a cleaner approach: define a 128-bit constant of two 3.0s, then broadcast to 256-bit. */
	/* Actually, I already have .Ldiv3 with two 64-bit halves. Let me just use vinsertf128 or vperm2f128. */
	/* Simplest: reload from .Ldiv3 into ymm0 (16 bytes), then vperm2f128 to duplicate. */
	/* But I already loaded into ymm2. Let me fix the constant and reload. */
	
	/* Let me restructure: define .Ldiv3 as 16 bytes (two doubles of 3.0), 
	   load into ymm0, then vinsertf128 or vperm2f128 to get four 3.0s in ymm2. */
	
	/* Actually, the simplest fix: make .Ldiv3 contain four 3.0 values (32 bytes) and use vmovupd. */
	/* But that wastes space. Alternative: load 128 bits, then broadcast. */
	
	/* Let me just use a different approach in the code below. I'll reload properly. */
	
	vmovupd	.Ldiv3(%rip), %ymm0
	vinsertf128	$1, %ymm0, %ymm0, %ymm2  /* ymm2 = [3.0, 3.0, 3.0, 3.0] */
	
	/* Main loop: for each half-step */
.Louter_loop:
	cmpq	$0, %rdi
	jle	.Lend_outer

	/* Vector part: i from 1 to r8-1, step 4 */
	movq	$1, %rax

.Lvec_loop:
	cmpq	%r8, %rax
	jge	.Lvec_done

	/* src = rdx, dst = rcx */
	/* i = rax */
	/* Load src[i-1..i+2]: address = rdx + 8*rax - 8 */
	/* Load src[i..i+3]:   address = rdx + 8*rax */
	/* Load src[i+1..i+4]: address = rdx + 8*rax + 8 */
	
	lea	-8(%rax, %rdx, 8), %r10
	lea	(%rax, %rdx, 8), %r11
	lea	8(%rax, %rdx, 8), %r12
	
	vmovupd	(%r10), %ymm0  /* src[i-1..i+2] */
	vmovupd	(%r11), %ymm1  /* src[i..i+3] */
	vmovupd	(%r12), %ymm3  /* src[i+1..i+4] */
	
	vaddpd	%ymm0, %ymm1, %ymm1  /* ymm1 = src[i-1..i+2] + src[i..i+3] */
	vaddpd	%ymm1, %ymm3, %ymm1  /* ymm1 = sum of three */
	vdivpd	%ymm2, %ymm1, %ymm1  /* ymm1 = avg */
	
	/* Store to dst[i..i+3]: address = rcx + 8*rax */
	lea	(%rax, %rcx, 8), %r13
	vmovupd	%ymm1, (%r13)
	
	addq	$4, %rax
	jmp	.Lvec_loop

.Lvec_done:
	/* Scalar part: i from r8 to n-2 (i.e., while i < n-1 = r9) */
	cmpq	%r9, %rax
	jge	.Lscalar_done

.Lscalar_loop:
	cmpq	%r9, %rax
	jge	.Lscalar_done
	
	/* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
	lea	-8(%rax, %rdx, 8), %r10
	lea	(%rax, %rdx, 8), %r11
	lea	8(%rax, %rdx, 8), %r12
	
	vmovsd	(%r10), %xmm0  /* src[i-1] */
	vmovsd	(%r11), %xmm1  /* src[i] */
	vmovsd	(%r12), %xmm3  /* src[i+1] */
	
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm1
	vdivsd	.Ldiv3(%rip), %xmm1, %xmm1  /* Hmm, .Ldiv3 is two doubles, vmovsd reads first 8 bytes = 3.0 */
	
	lea	(%rax, %rcx, 8), %r13
	vmovsd	%xmm1, (%r13)
	
	addq	$1, %rax
	jmp	.Lscalar_loop

.Lscalar_done:
	/* Swap rdx and rcx */
	xchgq	%rdx, %rcx
	
	/* Decrement half-step counter */
	decq	%rdi
	jmp	.Louter_loop

.Lend_outer:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d
