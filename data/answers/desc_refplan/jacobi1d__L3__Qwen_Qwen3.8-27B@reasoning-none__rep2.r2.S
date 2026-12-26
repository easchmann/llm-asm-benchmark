	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 16
.Ldiv3:
	.long	0x3F0921FB54442D18, 0x3F0921FB54442D18, 0x3F0921FB54442D18, 0x3F0921FB54442D18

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

	/* Load 3.0 broadcast into ymm2 (4 copies of 3.0 = 32 bytes) */
	vmovupd	.Ldiv3(%rip), %ymm2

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
	
	vmovupd	-8(%rdx, %rax, 8), %ymm0  /* src[i-1..i+2] */
	vmovupd	(%rdx, %rax, 8), %ymm1     /* src[i..i+3] */
	vmovupd	8(%rdx, %rax, 8), %ymm3     /* src[i+1..i+4] */
	
	vaddpd	%ymm0, %ymm1, %ymm1  /* ymm1 = src[i-1..i+2] + src[i..i+3] */
	vaddpd	%ymm1, %ymm3, %ymm1  /* ymm1 = sum of three */
	vdivpd	%ymm2, %ymm1, %ymm1  /* ymm1 = avg */
	
	/* Store to dst[i..i+3]: address = rcx + 8*rax */
	vmovupd	%ymm1, (%rcx, %rax, 8)
	
	addq	$4, %rax
	jmp	.Lvec_loop

.Lvec_done:
	/* Scalar part: i from rax to n-2 (i.e., while i < n-1 = r9) */
.Lscalar_loop:
	cmpq	%r9, %rax
	jge	.Lscalar_done
	
	/* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
	vmovsd	-8(%rdx, %rax, 8), %xmm0  /* src[i-1] */
	vmovsd	(%rdx, %rax, 8), %xmm1    /* src[i] */
	vmovsd	8(%rdx, %rax, 8), %xmm3   /* src[i+1] */
	
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm1
	vdivsd	.Ldiv3(%rip), %xmm1, %xmm1
	
	vmovsd	%xmm1, (%rcx, %rax, 8)
	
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
