/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64, GNU assembler (AT&T syntax).
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For every time step it performs one Jacobi-style 7-point stencil
 * sweep A -> B followed by B -> A, touching only interior elements
 * (1 <= i, j, k <= n-2).  The arithmetic follows the reference
 * expression exactly (same operation order, plain add/sub/mul, no FMA).
 *
 * Register usage (persists across passes):
 *   rbx = 2*tsteps (pass counter; two passes per time step)
 *   r12 = n
 *   r13 = source array X
 *   r14 = destination array Y (swapped with r13 between passes)
 *   r15 = i-loop counter          r10 = element index of (i, j, 0)
 *   r11 = j-loop counter
 * Per row: rax = &A[i][j][k], rdx = &B[i][j][k],
 *          r8  = &A[i-1][j][k], r9 = &A[i][j-1][k],
 *          rsi = 8*n^2 (i stride), rdi = 8*n (j stride),
 *          rcx = full-vector count, rbp = scalar remainder count.
 */
	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdx, %r13		/* source  = A */
	mov	%rcx, %r14		/* dest    = B */
	mov	%rdi, %rbx
	add	%rbx, %rbx		/* 2 * tsteps passes */
	mov	%rsi, %r12		/* n */

	vbroadcastsd	.LC0(%rip), %ymm15	/* 0.125 in every lane */

.Lpass:
	/* rsi = 8*n^2 : byte stride along i */
	mov	%r12, %rsi
	imul	%rsi, %rsi
	shl	$3, %rsi
	/* rdi = 8*n : byte stride along j */
	imul	$8, %r12, %rdi
	/* element index of (i=1, j=1, k=0) is 1*n^2 + 1*n */
	mov	%r12, %r10
	imul	%r10, %r10
	add	%r12, %r10
	/* i-loop trips = n-2 */
	mov	%r12, %r15
	sub	$2, %r15

.Li:
	mov	%r12, %r11
	sub	$2, %r11		/* j-loop trips = n-2 */

.Lj:
	/* set up row pointers for k = 1 */
	lea	8(%r13,%r10,8), %rax	/* &Src[i][j][1]  */
	lea	8(%r14,%r10,8), %rdx	/* &Dst[i][j][1]  */
	mov	%rax, %r8
	sub	%rsi, %r8		/* &Src[i-1][j][1] */
	mov	%rax, %r9
	sub	%rdi, %r9		/* &Src[i][j-1][1] */
	mov	%r12, %rcx
	sub	$2, %rcx
	shr	$2, %rcx		/* full 4-lane vectors */
	mov	%r12, %rbp
	sub	$2, %rbp
	and	$3, %rbp		/* scalar remainder */
	test	%rcx, %rcx
	jz	.Lrem

	/* ---- vectorized interior (4 k-values per iteration) ---- */
.Lv:
	vmovupd	(%rax), %ymm0		/* A(i,j,k..k+3)       */
	vmovupd	8(%rax), %ymm1		/* A(i,j,k+1)          */
	vmovupd	-8(%rax), %ymm2		/* A(i,j,k-1)          */
	vmovupd	(%rax,%rsi), %ymm3	/* A(i+1,j,k)          */
	vmovupd	(%r8), %ymm4		/* A(i-1,j,k)          */
	vmovupd	(%rax,%rdi), %ymm5	/* A(i,j+1,k)          */
	vmovupd	(%r9), %ymm6		/* A(i,j-1,k)          */
	vaddpd	%ymm0, %ymm0, %ymm7	/* 2*A(i,j,k)          */
	vsubpd	%ymm7, %ymm3, %ymm3	/* A(i+1)-2A           */
	vaddpd	%ymm4, %ymm3, %ymm3	/* + A(i-1)            */
	vmulpd	%ymm15, %ymm3, %ymm3	/* t1 = 0.125*(...)    */
	vsubpd	%ymm7, %ymm5, %ymm5	/* A(i,j+1)-2A         */
	vaddpd	%ymm6, %ymm5, %ymm5	/* + A(i,j-1)          */
	vmulpd	%ymm15, %ymm5, %ymm5	/* t2 = 0.125*(...)    */
	vsubpd	%ymm7, %ymm1, %ymm1	/* A(i,j,k+1)-2A       */
	vaddpd	%ymm2, %ymm1, %ymm1	/* + A(i,j,k-1)        */
	vmulpd	%ymm15, %ymm1, %ymm1	/* t3 = 0.125*(...)    */
	vaddpd	%ymm5, %ymm3, %ymm3	/* t1 + t2             */
	vaddpd	%ymm1, %ymm3, %ymm3	/* + t3                */
	vaddpd	%ymm0, %ymm3, %ymm3	/* + A(i,j,k)          */
	vmovupd	%ymm3, (%rdx)
	add	$32, %rax
	add	$32, %rdx
	add	$32, %r8
	add	$32, %r9
	dec	%rcx
	jnz	.Lv

.Lrem:
	test	%rbp, %rbp
	jz	.Lrowend

	/* ---- scalar remainder (1..3 elements) ---- */
.Ls:
	vmovsd	(%rax), %xmm0
	vmovsd	8(%rax), %xmm1
	vmovsd	-8(%rax), %xmm2
	vmovsd	(%rax,%rsi), %xmm3
	vmovsd	(%r8), %xmm4
	vmovsd	(%rax,%rdi), %xmm5
	vmovsd	(%r9), %xmm6
	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx)
	add	$8, %rax
	add	$8, %rdx
	add	$8, %r8
	add	$8, %r9
	dec	%rbp
	jnz	.Ls

.Lrowend:
	add	%r12, %r10		/* next row: index += n */
	dec	%r11
	jnz	.Lj
	/* next i-line: extra +2n elements (total i stride n^2) */
	lea	(%r10,%r12,2), %r10
	dec	%r15
	jnz	.Li

	/* swap roles: A <-> B, then run the second pass */
	xchg	%r14, %r13
	dec	%rbx
	jnz	.Lpass

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.LC0:
	.double	0.125
