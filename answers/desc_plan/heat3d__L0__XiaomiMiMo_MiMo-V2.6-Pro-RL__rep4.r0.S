/* heat3d(tsteps, n, A, B) — x86-64 SysV, GNU as, AT&T, SSE2/AVX only.
 *    AT(X,i,j,k) = X[((i)*n + (j))*n + k]   (last index fastest, 8 bytes/double)
 * Each time step = 2 sweeps (A->B, then B->A); only interior points are written.
 */

	.text
	.p2align 4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* rdi = tsteps, rsi = n, rdx = A (src), rcx = B (dst) */

	leaq	0(,%rsi,8), %r8		/* r8  = jstride = 8*n          */
	imulq	%rsi, %r8, %r9		/* r9  = istride = 8*n*n        */
	leaq	-2(%rsi), %r14		/* r14 = m       = n-2          */
	movq	%r8, %r12
	negq	%r12			/* r12 = -jstride               */
	movq	%r9, %r13
	negq	%r13			/* r13 = -istride               */
	addq	%rdi, %rdi		/* rdi = 2*tsteps  (sweeps)     */

	vbroadcastsd .LC0(%rip), %ymm15	/* 0.125 in all 4 lanes */
	vbroadcastsd .LC1(%rip), %ymm14	/* 2.0   in all 4 lanes */

	testq	%rdi, %rdi
	jz	.Ldone

	.p2align 4
.Lsweep:
	leaq	(%rdx,%r9,1), %rax
	leaq	8(%rax,%r8,1), %rax	/* src[1][1][1] */
	leaq	(%rcx,%r9,1), %rbx
	leaq	8(%rbx,%r8,1), %rbx	/* dst[1][1][1] */

	movq	%r14, %r10		/* i = 1 .. n-2 */

	.p2align 4
.Li:
	movq	%r14, %r11		/* j = 1 .. n-2 */

.Lj:
	movq	%r14, %rsi
	shrq	$2, %rsi		/* nvec = (n-2)/4 */
	jz	.Lvec_done

	.p2align 4
	/* vector body: 4 doubles per iteration, k = 1 .. n-2 in chunks of 4 */
.Lvec:
	vmovupd	(%rax), %ymm0			/* centre            */
	vmulpd	%ymm14, %ymm0, %ymm1		/* 2.0 * centre      */

	/* i-term */
	vmovupd	(%rax,%r9,1), %ymm2		/* src[i+1]          */
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rax,%r13,1), %ymm3		/* src[i-1]          */
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2

	/* j-term */
	vmovupd	(%rax,%r8,1), %ymm4		/* src[j+1]          */
	vsubpd	%ymm1, %ymm4, %ymm4
	vmovupd	(%rax,%r12,1), %ymm5		/* src[j-1]          */
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4

	/* k-term */
	vmovupd	8(%rax), %ymm6			/* src[k+1]          */
	vsubpd	%ymm1, %ymm6, %ymm6
	vmovupd	-8(%rax), %ymm7			/* src[k-1]          */
	vaddpd	%ymm7, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6

	/* ((i + j) + k) + centre  — same order as the C expression */
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx)

	addq	$32, %rax
	addq	$32, %rbx
	decq	%rsi
	jnz	.Lvec

.Lvec_done:
	movq	%r14, %rsi
	andq	$3, %rsi		/* ntail = (n-2) & 3 */
	jz	.Ltail_done

	.p2align 4
	/* scalar tail: one double per iteration */
.Lscal:
	vmovsd	(%rax), %xmm0			/* centre            */
	vmulsd	%xmm14, %xmm0, %xmm1		/* 2.0 * centre      */

	vmovsd	(%rax,%r9,1), %xmm2		/* i+1               */
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rax,%r13,1), %xmm3		/* i-1               */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2

	vmovsd	(%rax,%r8,1), %xmm4		/* j+1               */
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovsd	(%rax,%r12,1), %xmm5		/* j-1               */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4

	vmovsd	8(%rax), %xmm6			/* k+1               */
	vsubsd	%xmm1, %xmm6, %xmm6
	vmovsd	-8(%rax), %xmm7			/* k-1               */
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm15, %xmm6, %xmm6

	vaddsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx)

	addq	$8, %rax
	addq	$8, %rbx
	decq	%rsi
	jnz	.Lscal

.Ltail_done:
	/* walkers sit on k = n-1; +2 elements -> (j+1, 1) */
	addq	$16, %rax
	addq	$16, %rbx
	decq	%r11
	jnz	.Lj

	/* walkers sit on (i, n-1, 1); +2*jstride -> (i+1, 1, 1) */
	leaq	(%rax,%r8,2), %rax
	leaq	(%rbx,%r8,2), %rbx
	decq	%r10
	jnz	.Li

	/* swap roles of A and B for the next sweep (B -> A, then A -> B, ...) */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lsweep

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align 3
.LC0:
	.double	0.125
.LC1:
	.double	2.0

	.section	.note.GNU-stack,"",@progbits
