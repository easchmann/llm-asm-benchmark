/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  x86-64, System V ABI, GNU assembler (AT&T syntax), no function calls.
 *
 *  Memory layout: element (i,j,k) is at offset ((i*n + j)*n + k)*8,
 *  i.e. 8*n*n bytes per i-plane, 8*n bytes per j-line.
 *
 *  rdi is converted to 2*tsteps sweeps; rdx is the source array and rcx the
 *  destination array, and the two are swapped after every sweep, so the first
 *  sweep goes A -> B, the second B -> A, and so on.
 *
 *  r11 = n-1 is the exclusive limit of the i-loop, the j-loop and of the scalar
 *  part of the k-loop.  During the vector part of the k-loop r11 is temporarily
 *  reduced to n-4: a 4-wide chunk starting at k is legal while k+3 <= n-2, i.e.
 *  while k <= n-5, i.e. while k < n-4.  It is restored to n-1 right after that
 *  loop.  (No scratch register is needed for the test, r13 keeps line (i,j+1).)
 *
 *  Registers:
 *    rdi  sweeeps left      rsi  8*n (j stride)
 *    rdx  source base       rcx  destination base
 *    r15  8*n*n (i stride)  r11  n-1 (loop limit)
 *    r8   i                 r9   j                  r10  k
 *    rax  source line (i,j) r14  destination line (i,j)
 *    rbx  source line (i-1,j)  rbp  source line (i+1,j)
 *    r12  source line (i,j-1)  r13  source line (i,j+1)
 *    ymm15  0.125 broadcast to all four lanes
 *
 *  Only interior elements (1 <= i,j,k <= n-2) are ever stored, all loads of
 *  neighbours are always inside the source array.
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(%rdi,%rdi), %rdi		/* rdi = 2*tsteps (sweeps)	*/
	leaq	-1(%rsi), %r11			/* r11 = n-1			*/
	movq	%rsi, %rax
	imulq	%rsi, %rax			/* rax = n*n			*/
	leaq	(,%rax,8), %r15			/* r15 = 8*n*n			*/
	leaq	(,%rsi,8), %rsi			/* rsi = 8*n			*/

	/* ymm15 = 0.125 in all four lanes */
	vmovddup	.LC125(%rip), %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15

	.p2align 4
.Lsweep:
	testq	%rdi, %rdi
	jz	.Lfinish

	movq	$1, %r8				/* i = 1			*/
	.p2align 4
.Li:
	cmpq	%r11, %r8
	jge	.Li_done

	movq	%r15, %rax
	imulq	%r8, %rax			/* rax = i*8*n*n		*/
	leaq	(%rcx,%rax), %r14		/* destination plane base	*/
	addq	%rdx, %rax			/* source plane base		*/

	movq	$1, %r9				/* j = 1			*/
	addq	%rsi, %rax
	addq	%rsi, %r14			/* lines (i,1) so far		*/
	.p2align 4
.Lj:
	cmpq	%r11, %r9
	jge	.Lj_done

	/* rax = source line (i,j), r14 = destination line (i,j) */
	movq	%rax, %rbx
	subq	%r15, %rbx			/* source line (i-1,j)		*/
	leaq	(%rax,%r15), %rbp		/* source line (i+1,j)		*/
	movq	%rax, %r12
	subq	%rsi, %r12			/* source line (i,j-1)		*/
	leaq	(%rax,%rsi), %r13		/* source line (i,j+1)		*/

	movq	$1, %r10			/* k = 1			*/
	subq	$3, %r11			/* vector loop limit: k < n-4	*/
	.p2align 4
.Lk_vec:
	cmpq	%r11, %r10
	jge	.Lk_vec_done

	/* ---- vector part: elements k .. k+3 ---- */
	vmovupd	(%rax,%r10,8), %ymm0		/* centre			*/
	vaddpd	%ymm0, %ymm0, %ymm3		/* 2 * centre			*/

	/* second difference along i */
	vmovupd	(%rbp,%r10,8), %ymm2		/* (i+1,j,k)			*/
	vmovupd	(%rbx,%r10,8), %ymm1		/* (i-1,j,k)			*/
	vsubpd	%ymm3, %ymm2, %ymm4		/* (i+1) - 2c			*/
	vaddpd	%ymm1, %ymm4, %ymm4		/* + (i-1)	= d_i		*/
	vmulpd	%ymm15, %ymm4, %ymm4		/* 0.125 * d_i			*/
	vaddpd	%ymm0, %ymm4, %ymm5		/* c + 0.125*d_i		*/

	/* second difference along j */
	vmovupd	(%r13,%r10,8), %ymm2		/* (i,j+1,k)			*/
	vmovupd	(%r12,%r10,8), %ymm1		/* (i,j-1,k)			*/
	vsubpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm1, %ymm4, %ymm4		/* d_j				*/
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm5, %ymm4, %ymm5

	/* second difference along k */
	vmovupd	8(%rax,%r10,8), %ymm2		/* (i,j,k+1)			*/
	vmovupd	-8(%rax,%r10,8), %ymm1		/* (i,j,k-1)			*/
	vsubpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm1, %ymm4, %ymm4		/* d_k				*/
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm5, %ymm4, %ymm5

	vmovupd	%ymm5, (%r14,%r10,8)
	addq	$4, %r10
	jmp	.Lk_vec

.Lk_vec_done:
	addq	$3, %r11			/* r11 = n-1 again		*/
	.p2align 4
.Lk_sca:
	cmpq	%r11, %r10
	jge	.Lk_done

	/* ---- scalar part: element k (same formula, same order) ---- */
	vmovsd	(%rax,%r10,8), %xmm0		/* centre			*/
	vaddsd	%xmm0, %xmm0, %xmm3		/* 2 * centre			*/

	vmovsd	(%rbp,%r10,8), %xmm2		/* (i+1,j,k)			*/
	vmovsd	(%rbx,%r10,8), %xmm1		/* (i-1,j,k)			*/
	vsubsd	%xmm3, %xmm2, %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4		/* d_i				*/
	vmulsd	.LC125(%rip), %xmm4, %xmm4
	vaddsd	%xmm0, %xmm4, %xmm5

	vmovsd	(%r13,%r10,8), %xmm2		/* (i,j+1,k)			*/
	vmovsd	(%r12,%r10,8), %xmm1		/* (i,j-1,k)			*/
	vsubsd	%xmm3, %xmm2, %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4		/* d_j				*/
	vmulsd	.LC125(%rip), %xmm4, %xmm4
	vaddsd	%xmm5, %xmm4, %xmm5

	vmovsd	8(%rax,%r10,8), %xmm2		/* (i,j,k+1)			*/
	vmovsd	-8(%rax,%r10,8), %xmm1		/* (i,j,k-1)			*/
	vsubsd	%xmm3, %xmm2, %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4		/* d_k				*/
	vmulsd	.LC125(%rip), %xmm4, %xmm4
	vaddsd	%xmm5, %xmm4, %xmm5

	vmovsd	%xmm5, (%r14,%r10,8)

	incq	%r10
	jmp	.Lk_sca

.Lk_done:
	incq	%r9
	addq	%rsi, %rax
	addq	%rsi, %r14
	jmp	.Lj

.Lj_done:
	incq	%r8
	jmp	.Li

.Li_done:
	/* swap source and destination for the next sweep */
	movq	%rdx, %r8
	movq	%rcx, %rdx
	movq	%r8, %rcx
	decq	%rdi
	jnz	.Lsweep

.Lfinish:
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
	.align	32
.LC125:
	.double	0.125
	.double	0.125
	.double	0.125
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
