/* heat3d: 3-D 7-point Jacobi stencil (Polybench style)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Element (i,j,k) is at A[(i*n + j)*n + k].
 * Per sweep (src -> dst), for 1 <= i,j,k <= n-2:
 *
 *   dst = src[i][j][k]
 *       + 0.125*((src[i+1][j][k] - 2*src[i][j][k]) + src[i-1][j][k])
 *       + 0.125*((src[i][j+1][k] - 2*src[i][j][k]) + src[i][j-1][k])
 *       + 0.125*((src[i][j][k+1] - 2*src[i][j][k]) + src[i][j][k-1])
 *
 * evaluated left-to-right with plain mul/add (no FMA, no reassociation)
 * so the result is bit-identical to the straightforward C code.
 */

	.text

/* ------------------------------------------------------------------ *
 * SWEEP macro
 *
 * Inputs:  %r8  = src base pointer
 *          %r9  = dst base pointer
 *          %r10 = stride_i in bytes (n*n*8)
 *          %r11 = stride_j in bytes (n*8)
 *          %rbp = interior count (n-2)
 *          %ymm8 = broadcast 0.125
 *          32(%rsp) / 40(%rsp) = scratch slots
 *
 * Clobbers: rax, rbx, rcx, rsi, rdi, r12, r13, r14, r15, ymm2-ymm5,
 *           ymm10-ymm15
 * ------------------------------------------------------------------ */
	.macro	SWEEP id

	/* &src[1][1][0] */
	mov	%r8, %rax
	add	%r10, %rax
	add	%r11, %rax
	mov	%rax, 32(%rsp)
	/* &dst[1][1][0] */
	mov	%r9, %rax
	add	%r10, %rax
	add	%r11, %rax
	mov	%rax, 40(%rsp)

	mov	%rbp, %rbx		/* i counter */

.Li\id:
	mov	32(%rsp), %r12		/* &src[i][1][0] */
	mov	40(%rsp), %r13		/* &dst[i][1][0] */
	mov	%rbp, %r14		/* j counter   */

.Lj\id:
	lea	(%r12,%r10), %rax	/* &src[i+1][j][0] */
	mov	%r12, %rdx
	sub	%r10, %rdx		/* &src[i-1][j][0] */
	lea	(%r12,%r11), %rsi	/* &src[i][j+1][0] */
	mov	%r12, %rdi
	sub	%r11, %rdi		/* &src[i][j-1][0] */

	mov	$8, %rcx		/* byte offset of k = 1 */
	mov	%rbp, %r15		/* k counter */

/* ---- 8 doubles per iteration ---- */
.Lk8\id:
	cmp	$8, %r15
	jb	.Lk4chk\id

	vmovupd	(%r12,%rcx), %ymm2
	vmovupd	32(%r12,%rcx), %ymm12
	vaddpd	%ymm2, %ymm2, %ymm10		/* 2*c */
	vaddpd	%ymm12, %ymm12, %ymm11

	vmovupd	(%rax,%rcx), %ymm3
	vmovupd	32(%rax,%rcx), %ymm13
	vsubpd	%ymm10, %ymm3, %ymm3
	vsubpd	%ymm11, %ymm13, %ymm13
	vaddpd	(%rdx,%rcx), %ymm3, %ymm3
	vaddpd	32(%rdx,%rcx), %ymm13, %ymm13
	vmulpd	%ymm8, %ymm3, %ymm3
	vmulpd	%ymm8, %ymm13, %ymm13
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm13, %ymm12, %ymm12

	vmovupd	(%rsi,%rcx), %ymm4
	vmovupd	32(%rsi,%rcx), %ymm14
	vsubpd	%ymm10, %ymm4, %ymm4
	vsubpd	%ymm11, %ymm14, %ymm14
	vaddpd	(%rdi,%rcx), %ymm4, %ymm4
	vaddpd	32(%rdi,%rcx), %ymm14, %ymm14
	vmulpd	%ymm8, %ymm4, %ymm4
	vmulpd	%ymm8, %ymm14, %ymm14
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm14, %ymm12, %ymm12

	vmovupd	8(%r12,%rcx), %ymm5
	vmovupd	40(%r12,%rcx), %ymm15
	vsubpd	%ymm10, %ymm5, %ymm5
	vsubpd	%ymm11, %ymm15, %ymm15
	vaddpd	-8(%r12,%rcx), %ymm5, %ymm5
	vaddpd	24(%r12,%rcx), %ymm15, %ymm15
	vmulpd	%ymm8, %ymm5, %ymm5
	vmulpd	%ymm8, %ymm15, %ymm15
	vaddpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm15, %ymm12, %ymm12

	vmovupd	%ymm2, (%r13,%rcx)
	vmovupd	%ymm12, 32(%r13,%rcx)

	add	$64, %rcx
	sub	$8, %r15
	jmp	.Lk8\id

/* ---- one block of 4 doubles ---- */
.Lk4chk\id:
	cmp	$4, %r15
	jb	.Ltail\id

	vmovupd	(%r12,%rcx), %ymm2
	vaddpd	%ymm2, %ymm2, %ymm10

	vmovupd	(%rax,%rcx), %ymm3
	vsubpd	%ymm10, %ymm3, %ymm3
	vaddpd	(%rdx,%rcx), %ymm3, %ymm3
	vmulpd	%ymm8, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	vmovupd	(%rsi,%rcx), %ymm4
	vsubpd	%ymm10, %ymm4, %ymm4
	vaddpd	(%rdi,%rcx), %ymm4, %ymm4
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	8(%r12,%rcx), %ymm5
	vsubpd	%ymm10, %ymm5, %ymm5
	vaddpd	-8(%r12,%rcx), %ymm5, %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	%ymm2, (%r13,%rcx)

	add	$32, %rcx
	sub	$4, %r15

/* ---- scalar remainder ---- */
.Ltail\id:
	test	%r15, %r15
	jz	.Lkend\id
.Lk1\id:
	vmovsd	(%r12,%rcx), %xmm2
	vaddsd	%xmm2, %xmm2, %xmm10

	vmovsd	(%rax,%rcx), %xmm3
	vsubsd	%xmm10, %xmm3, %xmm3
	vaddsd	(%rdx,%rcx), %xmm3, %xmm3
	vmulsd	%xmm8, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmovsd	(%rsi,%rcx), %xmm4
	vsubsd	%xmm10, %xmm4, %xmm4
	vaddsd	(%rdi,%rcx), %xmm4, %xmm4
	vmulsd	%xmm8, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	8(%r12,%rcx), %xmm5
	vsubsd	%xmm10, %xmm5, %xmm5
	vaddsd	-8(%r12,%rcx), %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	%xmm2, (%r13,%rcx)

	add	$8, %rcx
	dec	%r15
	jnz	.Lk1\id

.Lkend\id:
	add	%r11, %r12		/* next j row */
	add	%r11, %r13
	dec	%r14
	jnz	.Lj\id

	mov	32(%rsp), %rax		/* next i plane */
	add	%r10, %rax
	mov	%rax, 32(%rsp)
	mov	40(%rsp), %rax
	add	%r10, %rax
	mov	%rax, 40(%rsp)
	dec	%rbx
	jnz	.Li\id

	.endm

/* ------------------------------------------------------------------ */

	.globl	heat3d
	.type	heat3d, @function
	.align	16
heat3d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp

	mov	%rdi, 0(%rsp)		/* tsteps */
	mov	%rdx, 8(%rsp)		/* A      */
	mov	%rcx, 16(%rsp)		/* B      */

	test	%rdi, %rdi
	jle	.Ldone

	mov	%rsi, %rax
	sub	$2, %rax		/* interior count = n-2 */
	jle	.Ldone
	mov	%rax, %rbp

	mov	%rsi, %r11
	shl	$3, %r11		/* stride_j = n*8 */
	mov	%rsi, %rax
	imul	%rsi, %rax
	shl	$3, %rax
	mov	%rax, %r10		/* stride_i = n*n*8 */

	vbroadcastsd	.Lconst125(%rip), %ymm8

.Ltloop:
	/* A -> B */
	mov	8(%rsp), %r8
	mov	16(%rsp), %r9
	SWEEP	1

	/* B -> A */
	mov	16(%rsp), %r8
	mov	8(%rsp), %r9
	SWEEP	2

	decq	0(%rsp)
	jnz	.Ltloop

.Ldone:
	vzeroupper
	add	$64, %rsp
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
.Lconst125:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
