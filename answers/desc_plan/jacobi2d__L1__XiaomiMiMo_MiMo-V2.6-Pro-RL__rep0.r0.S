/*
 * jacobi2d
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A, B are n x n double matrices stored row-major: element (i,j) lives at
 * base + 8*(i*n + j).  Only the interior (1 <= i,j <= n-2) is written.
 *
 * For each of tsteps timesteps two full sweeps are done, using the same code
 * with the source/destination bases exchanged:
 *
 *   phase 0: S = A, D = B ;  phase 1: S = B, D = A
 *
 *      D[i][j] = 0.2 * (S[i][j] + S[i][j-1] + S[i][j+1]
 *                       + S[i+1][j] + S[i-1][j])
 *
 * Register map (System V; all arguments are integer/pointer):
 *
 *   entry   %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B
 *
 *   %rbp  = row stride in bytes (8*n)
 *   %r15  = m = n-2   (interior rows and interior columns)
 *   %r14  = tsteps countdown
 *   %r12  = source base S   (A in phase 0, B in phase 1)
 *   %r13  = destination base D (B in phase 0, A in phase 1)
 *   %r10  = phase counter (2 sweeps per timestep)
 *   %r9   = row counter
 *   %rdx  = source window, row i   , at column j-1
 *   %rsi  = source window, row i-1 , at column j-1
 *   %rdi  = source window, row i+1 , at column j-1
 *   %rcx  = destination window, row i, at column j-1
 *   %rax  = AVX2 vector loop countdown
 *   %r8   = scalar tail countdown
 *
 *   ymm7   = 0.2 broadcast        xmm6 = 0.2 (scalar tail)
 *   ymm0 left, ymm1 center, ymm2 right, ymm3 up, ymm4 down, ymm5 accumulator
 *
 * Every row starts with the four windows at column 0 (= j-1 for j=1).  Within
 * a row the windows advance 8*(n-2) bytes, so stepping to the next row needs
 * only the remainder: stride - 8*(n-2) = 8*n - 8*n + 16 = +16 bytes.
 *
 * Callee-saved registers used: %rbp, %r12, %r13, %r14, %r15 (5 pushes = 40
 * bytes, which leaves %rsp 16-byte aligned at function entry/exit).  %rbx is
 * not modified and therefore not saved.
 */

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---- guards: tsteps > 0 and n >= 3 ------------------------------- */
	testq	%rdi, %rdi
	jle	.Ldone
	cmpq	$3, %rsi
	jl	.Ldone

	/* ---- setup ------------------------------------------------------ */
	movq	%rdx, %r12			/* S = A                      */
	movq	%rcx, %r13			/* D = B                      */
	movq	%rdi, %r14			/* tsteps                     */
	leaq	-2(%rsi), %r15			/* m = n-2                    */
	leaq	(,%rsi,8), %rbp			/* stride = 8*n               */

	vbroadcastsd	.Lc02(%rip), %ymm7	/* 0.2 x 4 (AVX2 SIMD)       */
	vmovsd		.Lc02(%rip), %xmm6	/* 0.2 (scalar tail)         */

	/* ---- timestep loop ---------------------------------------------- */
.Ltstep:
	movl	$2, %r10d			/* two sweeps per timestep    */

	/* ---- phase loop: 0 -> S=A,D=B ; 1 -> S=B,D=A -------------------- */
.Lphase:
	leaq	(%r12,%rbp), %rdx		/* source row 1, column 0     */
	leaq	(%r13,%rbp), %rcx		/* dest   row 1, column 0     */
	movq	%r15, %r9			/* rows: i = 1 .. n-2         */

	/* ---- row loop --------------------------------------------------- */
.Lrow:
	movq	%rdx, %rsi
	subq	%rbp, %rsi			/* row i-1 (border row 0 ok)  */
	movq	%rdx, %rdi
	addq	%rbp, %rdi			/* row i+1 (border row n-1 ok)*/

	movq	%r15, %rax
	shrq	$2, %rax			/* nvec = (n-2) >> 2          */
	testq	%rax, %rax
	jz	.Ltail

	/* ---- AVX2 vector loop: 4 interior columns per iteration --------- */
.Lvec:
	vmovupd		(%rdx), %ymm0		/* S[i  ][j-1 .. j+2]         */
	vmovupd		8(%rdx), %ymm1		/* S[i  ][j   .. j+3]         */
	vmovupd		16(%rdx), %ymm2		/* S[i  ][j+1 .. j+4]         */
	vmovupd		8(%rsi), %ymm3		/* S[i-1][j   .. j+3]         */
	vmovupd		8(%rdi), %ymm4		/* S[i+1][j   .. j+3]         */
	/* C order: (((center+left)+right)+down)+up                       */
	vaddpd		%ymm0, %ymm1, %ymm5
	vaddpd		%ymm2, %ymm5, %ymm5
	vaddpd		%ymm4, %ymm5, %ymm5
	vaddpd		%ymm3, %ymm5, %ymm5
	vmulpd		%ymm7, %ymm5, %ymm5	/* * 0.2                       */
	vmovupd		%ymm5, 8(%rcx)		/* D[i][j .. j+3]             */

	addq	$32, %rdx
	addq	$32, %rsi
	addq	$32, %rdi
	addq	$32, %rcx
	decq	%rax
	jnz	.Lvec

	/* ---- scalar tail: (n-2) & 3 elements --------------------------- */
.Ltail:
	movq	%r15, %r8
	andq	$3, %r8
	testq	%r8, %r8
	jz	.Lrownext

.Lscal:
	vmovsd		(%rdx), %xmm0		/* S[i  ][j-1]                */
	vmovsd		8(%rdx), %xmm1		/* S[i  ][j  ]                */
	vmovsd		16(%rdx), %xmm2		/* S[i  ][j+1]                */
	vmovsd		8(%rsi), %xmm3		/* S[i-1][j  ]                */
	vmovsd		8(%rdi), %xmm4		/* S[i+1][j  ]                */
	vaddsd		%xmm0, %xmm1, %xmm5
	vaddsd		%xmm2, %xmm5, %xmm5
	vaddsd		%xmm4, %xmm5, %xmm5
	vaddsd		%xmm3, %xmm5, %xmm5
	vmulsd		%xmm6, %xmm5, %xmm5	/* * 0.2                       */
	vmovsd		%xmm5, 8(%rcx)		/* D[i][j]                    */

	addq	$8, %rdx
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rcx
	decq	%r8
	jnz	.Lscal

.Lrownext:
	/* windows sit at column n-2; the step to the next row's column 0    */
	/* is stride - 8*(n-2) = 8*n - 8*n + 16 = 16 bytes.                 */
	addq	$16, %rdx
	addq	$16, %rcx
	decq	%r9
	jnz	.Lrow

	/* ---- next sweep: exchange source and destination ---------------- */
	xchgq	%r12, %r13
	decq	%r10
	jnz	.Lphase
	/* after the second exchange S = A and D = B again for the next
	 * timestep, so no explicit restore is needed.                       */

	decq	%r14
	jnz	.Ltstep

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align	8
.Lc02:
	.double	0.2

	.section .note.GNU-stack,"",@progbits
