/* heat3d.S -- x86-64, GNU as, AT&T syntax, System V ABI
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Implemented as 2*tsteps half-steps; source/destination (rdx/rcx)
 * are swapped after every half-step (first A -> B, then B -> A).
 *
 * Register use:
 *   rdi  half-steps remaining (2*tsteps)
 *   rsi  n
 *   rdx  source array
 *   rcx  destination array
 *   r15  8*n*n       (bytes per i-plane)
 *   r8   i, r9 = j, r10 = k
 *   r11  end of vector part over k: 1 + ((n-2) & -4)
 *   rax  source line  (i, j, 0)
 *   r14  dest   line  (i, j, 0)
 *   rbx  source line  (i-1, j, 0)
 *   rbp  source line  (i+1, j, 0)
 *   r12  source line  (i, j-1, 0)
 *   r13  source line  (i, j+1, 0)
 *   ymm15 = 0.125 broadcast; ymm0-ymm5 temporaries
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	addq	%rdi, %rdi			/* rdi = 2 * tsteps half-steps */

	movq	%rsi, %r15
	imulq	%rsi, %r15			/* n*n */
	leaq	(,%r15,8), %r15			/* r15 = 8*n*n */

	vbroadcastsd .Lc125(%rip), %ymm15	/* 0.125 in all lanes */

.Lhalfstep:
	testq	%rdi, %rdi
	je	.Ldone

	movl	$1, %r8d			/* i = 1 */
.Li_loop:
	leaq	1(%r8), %r10
	cmpq	%rsi, %r10
	jge	.Li_done			/* i+1 >= n  ->  i >= n-1 */

	movl	$1, %r9d			/* j = 1 */
.Lj_loop:
	leaq	1(%r9), %r10
	cmpq	%rsi, %r10
	jge	.Lj_done			/* j >= n-1 */

	/* rax = src + 8*((i*n + j)*n) = src + i*r15 + 8*j*n */
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%rdx, %rax
	leaq	(,%r9,8), %r10
	imulq	%rsi, %r10
	addq	%r10, %rax			/* rax = source line (i,j,0) */

	movq	%rax, %r14
	subq	%rdx, %r14
	addq	%rcx, %r14			/* r14 = dest line (i,j,0) */

	movq	%rax, %rbx
	subq	%r15, %rbx			/* rbx = line (i-1,j,0) */
	leaq	(%rax,%r15), %rbp		/* rbp = line (i+1,j,0) */
	leaq	(%rax,%rsi,8), %r13		/* r13 = line (i,j+1,0) */
	leaq	(,%rsi,8), %r10			/* 8*n */
	movq	%rax, %r12
	subq	%r10, %r12			/* r12 = line (i,j-1,0) */

	/* r11 = 1 + ((n-2) & -4) : first k not handled by vectors */
	leaq	-2(%rsi), %r11
	andq	$-4, %r11
	addq	$1, %r11

	movl	$1, %r10d			/* k = 1 */

	/* -------- vector part: 4 elements of k per iteration -------- */
.Lk_vector:
	cmpq	%r11, %r10
	jge	.Lk_vector_done

	vmovupd	(%rax,%r10,8), %ymm0		/* c = src(i,j,k..k+3) */
	vaddpd	%ymm0, %ymm0, %ymm2		/* 2c */

	vmovupd	(%rbp,%r10,8), %ymm1		/* src(i+1,j,k) */
	vsubpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rbx,%r10,8), %ymm3		/* src(i-1,j,k) */
	vaddpd	%ymm3, %ymm1, %ymm1		/* d_i */

	vmovupd	(%r13,%r10,8), %ymm3		/* src(i,j+1,k) */
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r12,%r10,8), %ymm4		/* src(i,j-1,k) */
	vaddpd	%ymm4, %ymm3, %ymm3		/* d_j */

	vmovupd	8(%rax,%r10,8), %ymm4		/* src(i,j,k+1) */
	vsubpd	%ymm2, %ymm4, %ymm4
	vmovupd	-8(%rax,%r10,8), %ymm5		/* src(i,j,k-1) */
	vaddpd	%ymm5, %ymm4, %ymm4		/* d_k */

	vmulpd	%ymm15, %ymm1, %ymm1		/* 0.125*d_i */
	vmulpd	%ymm15, %ymm3, %ymm3		/* 0.125*d_j */
	vmulpd	%ymm15, %ymm4, %ymm4		/* 0.125*d_k */
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1		/* + c */

	vmovupd	%ymm1, (%r14,%r10,8)		/* dst(i,j,k..k+3) */

	addq	$4, %r10
	jmp	.Lk_vector
.Lk_vector_done:

	/* -------- scalar part: remaining interior k -------- */
.Lk_scalar:
	leaq	1(%r10), %r11
	cmpq	%rsi, %r11
	jge	.Lk_scalar_done			/* k+1 >= n  ->  k >= n-1 */

	vmovsd	(%rax,%r10,8), %xmm0		/* c */
	vaddsd	%xmm0, %xmm0, %xmm2		/* 2c */

	vmovsd	(%rbp,%r10,8), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rbx,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1		/* d_i */

	vmovsd	(%r13,%r10,8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r12,%r10,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3		/* d_j */

	vmovsd	8(%rax,%r10,8), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vmovsd	-8(%rax,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4		/* d_k */

	vmulsd	%xmm15, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1		/* + c */

	vmovsd	%xmm1, (%r14,%r10,8)		/* dst(i,j,k) */

	addq	$1, %r10
	jmp	.Lk_scalar
.Lk_scalar_done:

	addq	$1, %r9				/* j++ */
	jmp	.Lj_loop
.Lj_done:
	addq	$1, %r8				/* i++ */
	jmp	.Li_loop
.Li_done:

	xchgq	%rdx, %rcx			/* swap source/destination */
	subq	$1, %rdi
	jmp	.Lhalfstep

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret
	.size	heat3d, .-heat3d

	.section .rodata
	.p2align 3
.Lc125:
	.double	0.125

	.section .note.GNU-stack,"",@progbits
