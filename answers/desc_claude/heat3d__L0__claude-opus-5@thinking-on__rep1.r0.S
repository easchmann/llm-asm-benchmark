/* heat3d: 3D 7-point Jacobi-style heat stencil, AVX implementation
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register allocation (long lived):
 *   rbx = n
 *   rbp = si  = n*n*8      (stride of the i index, in bytes)
 *   r12 = sj  = n*8        (stride of the j index, in bytes)
 *   r13 = A
 *   r14 = B
 *   r15 = remaining time steps
 *   ymm0 = { 0.125 x4 }
 *   ymm1 = { 2.0   x4 }
 *
 * Inside one sweep:
 *   r8  = src row base for current i (points at element (i,1,1))
 *   r9  = dst row base for current i
 *   rax = i counter, rcx = j counter, rdx = k counter
 *   rsi = byte offset of current j (j-1 rows worth of sj)
 *   rdi = pointer to src element (i-1, j, k)      -> center = (rdi,rbp)
 *   r10 = pointer to src element (i, j-1, k)      -> j+1    = (r10,r12,2)
 *   r11 = pointer to dst element (i, j, k)
 */

	.text

/* ---------------------------------------------------------------- */
/* One full sweep:  dst[interior] = stencil(src)                    */
/* \S = src base register, \D = dst base register                   */
/* ---------------------------------------------------------------- */
	.macro	SWEEP S, D
	lea	8(\S,%rbp), %r8		/* src + si + 8        */
	add	%r12, %r8		/* src + si + sj + 8   */
	lea	8(\D,%rbp), %r9
	add	%r12, %r9		/* dst + si + sj + 8   */
	lea	-2(%rbx), %rax		/* i count = n-2       */

1:	/* ---- i loop ---- */
	xor	%esi, %esi		/* j offset = 0        */
	lea	-2(%rbx), %rcx		/* j count = n-2       */

2:	/* ---- j loop ---- */
	lea	(%r8,%rsi), %rdi
	sub	%rbp, %rdi		/* p - si              */
	lea	(%r8,%rsi), %r10
	sub	%r12, %r10		/* p - sj              */
	lea	(%r9,%rsi), %r11	/* q                   */
	lea	-2(%rbx), %rdx		/* k count = n-2       */

	cmp	$4, %rdx
	jb	4f

3:	/* ---- k loop, 4 doubles at a time ---- */
	vmovupd	(%rdi,%rbp), %ymm2	/* c = A[i,j,k]        */
	vmulpd	%ymm1, %ymm2, %ymm3	/* 2*c                 */

	vmovupd	(%rdi,%rbp,2), %ymm4	/* A[i+1,j,k]          */
	vsubpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%rdi), %ymm4, %ymm4	/* + A[i-1,j,k]        */
	vmulpd	%ymm0, %ymm4, %ymm4	/* * 0.125   -> t1     */

	vmovupd	(%r10,%r12,2), %ymm5	/* A[i,j+1,k]          */
	vsubpd	%ymm3, %ymm5, %ymm5
	vaddpd	(%r10), %ymm5, %ymm5	/* + A[i,j-1,k]        */
	vmulpd	%ymm0, %ymm5, %ymm5	/* -> t2               */

	vmovupd	8(%rdi,%rbp), %ymm6	/* A[i,j,k+1]          */
	vsubpd	%ymm3, %ymm6, %ymm6
	vaddpd	-8(%rdi,%rbp), %ymm6, %ymm6	/* + A[i,j,k-1] */
	vmulpd	%ymm0, %ymm6, %ymm6	/* -> t3               */

	vaddpd	%ymm5, %ymm4, %ymm4	/* t1+t2               */
	vaddpd	%ymm6, %ymm4, %ymm4	/* +t3                 */
	vaddpd	%ymm2, %ymm4, %ymm4	/* +c                  */
	vmovupd	%ymm4, (%r11)

	add	$32, %rdi
	add	$32, %r10
	add	$32, %r11
	sub	$4, %rdx
	cmp	$4, %rdx
	jae	3b

4:
	test	%rdx, %rdx
	jz	6f

5:	/* ---- scalar remainder ---- */
	vmovsd	(%rdi,%rbp), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3

	vmovsd	(%rdi,%rbp,2), %xmm4
	vsubsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdi), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4

	vmovsd	(%r10,%r12,2), %xmm5
	vsubsd	%xmm3, %xmm5, %xmm5
	vaddsd	(%r10), %xmm5, %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5

	vmovsd	8(%rdi,%rbp), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vaddsd	-8(%rdi,%rbp), %xmm6, %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6

	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11)

	add	$8, %rdi
	add	$8, %r10
	add	$8, %r11
	dec	%rdx
	jnz	5b

6:
	add	%r12, %rsi		/* next j              */
	dec	%rcx
	jnz	2b

	add	%rbp, %r8		/* next i              */
	add	%rbp, %r9
	dec	%rax
	jnz	1b
	.endm

/* ---------------------------------------------------------------- */

	.globl	heat3d
	.type	heat3d, @function
heat3d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		/* tsteps */
	mov	%rsi, %rbx		/* n      */
	mov	%rdx, %r13		/* A      */
	mov	%rcx, %r14		/* B      */

	cmp	$3, %rbx
	jl	.Lout
	test	%r15, %r15
	jle	.Lout

	mov	%rbx, %r12
	shl	$3, %r12		/* sj = n*8    */
	mov	%rbx, %rax
	imul	%rbx, %rax
	shl	$3, %rax
	mov	%rax, %rbp		/* si = n*n*8  */

	vbroadcastsd	.LC0(%rip), %ymm0	/* 0.125 */
	vbroadcastsd	.LC1(%rip), %ymm1	/* 2.0   */

.Ltloop:
	SWEEP	%r13, %r14		/* B = stencil(A) */
	SWEEP	%r14, %r13		/* A = stencil(B) */
	dec	%r15
	jnz	.Ltloop

.Lout:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.LC0:	.double	0.125
.LC1:	.double	2.0

	.section	.note.GNU-stack,"",@progbits
