/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V, AT&T syntax, GNU assembler (.S).
 * Uses AVX (256-bit packed doubles) + SSE2 scalar; no AVX-512, no calls.
 *
 *   A,B : n*n*n doubles, element (i,j,k) lives at ((i*n)+j)*n + k (k contiguous)
 *   each step :  B = A + 0.125*(D_i A + D_j A + D_k A)
 *                A = B + 0.125*(D_i B + D_j B + D_k B)
 *   D_x = neighbour(x+1) - 2*centre + neighbour(x-1)
 *   only 1 <= i,j,k <= n-2 are written (boundaries untouched).
 *
 * Inner vectorisation: for a fixed (i,j) row the k direction is contiguous, so
 * a 4-doubles vector covers centres k..k+3 and the neighbouring vectors are
 * simply the unaligned loads at pointer-8*1 and pointer+8*1 (rows/planes are
 * reached through the scaled index registers).  A scalar tail of 0..3 elements
 * finishes every row.  The direction registers hold +n, -n, +n*n, -n*n.
 *
 * Register map (fixed):
 *   %rbx = n            %rbp = n*n
 *   %r12 = -n           %r13 = -n*n
 *   %r11 = byte offset of element (1,1,1) inside the blocks
 *   %r14 = source block, %r15 = destination block (swapped every half step)
 *   %r10 = tsteps left,  %esi = half steps left (2 per step)
 *   %rax = source walk pointer, %rdi = destination walk pointer
 *   %r8  = i counter, %r9 = j counter, %rcx/%rdx = k loop counters
 */

	.file	"heat3d.s"

	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align 4
heat3d:
	/* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbx		/* %rbx = n                       */
	movq	%rdx, %r14		/* %r14 = A                       */
	movq	%rcx, %r15		/* %r15 = B                       */
	movq	%rdi, %r10		/* %r10 = tsteps                  */

	movq	%rbx, %rbp
	imulq	%rbx, %rbp		/* %rbp = n*n                     */

	movq	%rbx, %r12
	negq	%r12			/* %r12 = -n                      */
	movq	%rbp, %r13
	negq	%r13			/* %r13 = -n*n                    */

	/* byte offset of element (1,1,1) = 8*(n*n + n + 1) */
	leaq	(%rbp,%rbx), %r11
	shlq	$3, %r11
	addq	$8, %r11

	/* 0.125 in vector and scalar form */
	vmovddup	.LC0(%rip), %xmm12
	vinsertf128	$1, %xmm12, %ymm12, %ymm12
	vmovsd		.LC0(%rip), %xmm13

	.p2align 4
.Lstep:
	movl	$2, %esi		/* 2 half steps per time step     */

	.p2align 4
.Lhalf:
	movq	%r11, %rax
	addq	%r14, %rax		/* source ptr at (1,1,1)          */
	movq	%r11, %rdi
	addq	%r15, %rdi		/* dest     ptr at (1,1,1)        */

	movq	%rbx, %r8
	subq	$2, %r8			/* i = 1 .. n-2                   */

.Li:
	movq	%rbx, %r9
	subq	$2, %r9			/* j = 1 .. n-2                   */

.Lj:
	movq	%rbx, %rcx
	subq	$2, %rcx		/* interior k values  (n-2)       */
	movq	%rcx, %rdx
	shrq	$2, %rcx		/* 4-wide vector groups           */
	andl	$3, %edx		/* scalar tail 0..3               */

	testq	%rcx, %rcx
	je	.Ltail

	.p2align 4
.Lvec:
	/* centre and its six neighbours for k .. k+3 */
	vmovupd	-8(%rax), %ymm1		/* A(i,j,k-1 .. k+2)              */
	vmovupd	(%rax), %ymm0		/* A(i,j,k   .. k+3)              */
	vmovupd	8(%rax), %ymm2		/* A(i,j,k+1 .. k+4)              */
	vmovupd	(%rax,%rbx,8), %ymm4	/* A(i,j+1,k .. k+3)              */
	vmovupd	(%rax,%r12,8), %ymm3	/* A(i,j-1,k .. k+3)              */
	vmovupd	(%rax,%rbp,8), %ymm6	/* A(i+1,j,k .. k+3)              */
	vmovupd	(%rax,%r13,8), %ymm5	/* A(i-1,j,k .. k+3)              */

	vaddpd	%ymm0, %ymm0, %ymm7		/* 2*c                          */
	vsubpd	%ymm7, %ymm2, %ymm8		/* (k+1) - 2c                   */
	vaddpd	%ymm1, %ymm8, %ymm8		/* D_k                          */
	vsubpd	%ymm7, %ymm4, %ymm9		/* (j+1) - 2c                   */
	vaddpd	%ymm3, %ymm9, %ymm9		/* D_j                          */
	vsubpd	%ymm7, %ymm6, %ymm10		/* (i+1) - 2c                   */
	vaddpd	%ymm5, %ymm10, %ymm10		/* D_i                          */
	vaddpd	%ymm9, %ymm10, %ymm10		/* D_i + D_j                    */
	vaddpd	%ymm8, %ymm10, %ymm10		/* D_i + D_j + D_k              */
	vmulpd	%ymm12, %ymm10, %ymm10		/* * 0.125                      */
	vaddpd	%ymm10, %ymm0, %ymm0		/* c + 0.125*(...)              */
	vmovupd	%ymm0, (%rdi)

	addq	$32, %rax
	addq	$32, %rdi
	decq	%rcx
	jne	.Lvec

.Ltail:
	testl	%edx, %edx
	je	.Lrowdone

	.p2align 4
.Lsca:
	vmovsd	-8(%rax), %xmm1
	vmovsd	(%rax), %xmm0
	vmovsd	8(%rax), %xmm2
	vmovsd	(%rax,%rbx,8), %xmm4
	vmovsd	(%rax,%r12,8), %xmm3
	vmovsd	(%rax,%rbp,8), %xmm6
	vmovsd	(%rax,%r13,8), %xmm5

	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm2, %xmm8
	vaddsd	%xmm1, %xmm8, %xmm8		/* D_k                          */
	vsubsd	%xmm7, %xmm4, %xmm9
	vaddsd	%xmm3, %xmm9, %xmm9		/* D_j                          */
	vsubsd	%xmm7, %xmm6, %xmm10
	vaddsd	%xmm5, %xmm10, %xmm10		/* D_i                          */
	vaddsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm8, %xmm10, %xmm10
	vmulsd	%xmm13, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)

	addq	$8, %rax
	addq	$8, %rdi
	decl	%edx
	jne	.Lsca

.Lrowdone:
	/* finished the row (i,j); next row starts 2 doubles further on */
	addq	$16, %rax
	addq	$16, %rdi
	decq	%r9
	jne	.Lj

	/* finished all rows of plane i; next plane starts 2*n doubles
	   further on (we are at (i,n-1,1) -> (i+1,1,1))                  */
	leaq	(%rax,%rbx,8), %rax
	leaq	(%rax,%rbx,8), %rax
	leaq	(%rdi,%rbx,8), %rdi
	leaq	(%rdi,%rbx,8), %rdi
	decq	%r8
	jne	.Li

	/* next half step: B -> A  (swap source and destination) */
	xchgq	%r14, %r15
	decl	%esi
	jne	.Lhalf

	decq	%r10
	jne	.Lstep

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.LC0:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
