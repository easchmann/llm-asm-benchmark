/*
 * jacobi1d.S  --  x86-64 (System V) implementation of jacobi1d
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *   Per timestep:
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *   A[0], A[n-1], B[0], B[n-1] are never modified.
 *
 * Note on plan section 3: the plan suggested scaling by a pre-rounded 1/3
 * constant; that can be off by 1 ulp with respect to the literal semantics
 * (average = sum / 3).  This implementation therefore divides by 3.0, which
 * is bit-exact with a plain C reference `sum / 3.0` and keeps the plan's
 * accumulation order (x0 + x1) + x2.
 *
 * ISA used: AVX (VEX-encoded 256-bit packed/scalar FP plus vbroadcastsd).
 * No AVX-512, no calls, no stack frame, no callee-saved registers touched.
 */

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	/* ---- entry guards ------------------------------------------------ */
	testq	%rdi, %rdi		/* tsteps <= 0 -> nothing to do      */
	jle	.Ldone
	cmpq	$2, %rsi		/* n <= 2 -> no interior element     */
	jle	.Ldone

	/* splat 3.0 into all 4 lanes of ymm4 */
	vbroadcastsd	.LC0(%rip), %ymm4

	/* rdi = tsteps, rsi = n, rdx = A, rrcx = B are kept for the whole run.
	   rax = vector group count G, r11 = tail count rem,
	   r8 = running read pointer, r9 = running write pointer.            */

.Ltimestep:
	/* ================= sweep 1 : read A, write B ====================== */
	leaq	-2(%rsi), %r11		/* m = n - 2                          */
	movq	%r11, %rax
	shrq	$2, %rax		/* G   = m >> 2   (# of 4-wide groups) */
	andq	$3, %r11		/* rem = m & 3                        */

	leaq	8(%rdx), %r8		/* read  ptr -> A[1]                  */
	leaq	8(%rcx), %r9		/* write ptr -> B[1]                  */

	testq	%rax, %rax
	je	.Ls1_tail
.Ls1_vec:
	vmovupd	-8(%r8), %ymm0		/* A[i-1 .. i+2]                      */
	vmovupd	0(%r8), %ymm1		/* A[i   .. i+3]                      */
	vmovupd	8(%r8), %ymm2		/* A[i+1 .. i+4]                      */
	vaddpd	%ymm1, %ymm0, %ymm3	/* (a0 + a1)                          */
	vaddpd	%ymm2, %ymm3, %ymm3	/* (a0 + a1) + a2                     */
	vdivpd	%ymm4, %ymm3, %ymm3	/* / 3                                */
	vmovupd	%ymm3, 0(%r9)
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jnz	.Ls1_vec

.Ls1_tail:
	testq	%r11, %r11
	je	.Ls2_begin
	movq	%r11, %rax
.Ls1_tloop:
	vmovsd	-8(%r8), %xmm0
	vaddsd	0(%r8), %xmm0, %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jnz	.Ls1_tloop

.Ls2_begin:
	/* ================= sweep 2 : read B, write A ====================== */
	leaq	-2(%rsi), %r11		/* m = n - 2                          */
	movq	%r11, %rax
	shrq	$2, %rax		/* G   = m >> 2                       */
	andq	$3, %r11		/* rem = m & 3                        */

	leaq	8(%rcx), %r8		/* read  ptr -> B[1]                  */
	leaq	8(%rdx), %r9		/* write ptr -> A[1]                  */

	testq	%rax, %rax
	je	.Ls2_tail
.Ls2_vec:
	vmovupd	-8(%r8), %ymm0
	vmovupd	0(%r8), %ymm1
	vmovupd	8(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vdivpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, 0(%r9)
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jnz	.Ls2_vec

.Ls2_tail:
	testq	%r11, %r11
	je	.Lnext_step
	movq	%r11, %rax
.Ls2_tloop:
	vmovsd	-8(%r8), %xmm0
	vaddsd	0(%r8), %xmm0, %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jnz	.Ls2_tloop

.Lnext_step:
	decq	%rdi			/* one timestep done                  */
	jnz	.Ltimestep

	/* ymm0..ymm4 are volatile per SysV ABI: nothing to restore */
.Ldone:
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
.LC0:
	.quad	0x4008000000000000	/* 3.0 */

	.section	.note.GNU-stack,"",@progbits
