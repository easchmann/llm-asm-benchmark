/*
 * heat3d(tsteps, n, A, B)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B);
 *
 *   A and B are n x n x n arrays, element (i,j,k) lives at offset
 *   ((i*n + j)*n + k)*8 = i*s_i + j*s_j + k*s_k,  s_k = 8, s_j = 8*n, s_i = 8*n*n.
 *
 *   One "step" = 2 half-sweeps:
 *      dest = src + 0.125*(D_i src + D_j src + D_k src),  interior points only,
 *   first A -> B, then B -> A.  2*tsteps such half-sweeps are performed, so the
 *   result ends in A for the A half-sweeps and in B for the B half-sweeps.
 *   Boundary cells are never written, only read.
 *
 *   The arithmetic follows the flat, left-to-right evaluation order of
 *      A[i][j][k] + 0.125 * (
 *              A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k] +
 *              A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k] +
 *              A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1] )
 *   that is, one chain of adds/subs followed by an exact multiplication by
 *   0.125 = 2^-3 and one final add, so no reassociation / FMA is used.
 *
 *   Registers:
 *     rdi = tsteps / k byte bound, rsi = n / k byte offset,
 *     rdx = A/B ptrs, rcx = B/A ptrs (incoming), later: rdx = j counter,
 *     rbx = half-sweep counter (2*tsteps), rbp = i counter (n-2),
 *     r12 = s_j = 8*n, r13 = n-2,
 *     r14 = source base, r15 = destination base (swapped every half-sweep),
 *     rax = row(i-1,j), r10 = row(i,j-1), r8 = row(i,j), r9 = row(i,j+1),
 *     r11 = row(i+1,j), rcx = dst(i,j).
 *
 *   GNU as, AT&T syntax, SysV ABI, x86-64, AVX (no AVX-512, no calls).
 */

	.file	"heat3d.S"
	.text

	.globl	heat3d
	.type	heat3d, @function
	.p2align	4
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	testq	%rdi, %rdi		/* nothing to do for tsteps <= 0 */
	jle	.Ldone
	cmpq	$3, %rsi		/* need at least one interior point */
	jl	.Ldone

	leaq	(%rdi,%rdi), %rbx	/* rbx = 2*tsteps half-sweeps        */
	movq	%rdx, %r14		/* r14 = source base      (A first)  */
	movq	%rcx, %r15		/* r15 = destination base (B first)  */
	movq	%rsi, %r12
	shlq	$3, %r12		/* r12 = s_j = 8*n                   */
	leaq	-2(%rsi), %r13		/* r13 = K = n-2 (interior count)    */

	.p2align	4
.Lsweep:
	/* s_i = 8*n*n = n * s_j (computed once per half-sweep) */
	leaq	2(%r13), %rax		/* rax = n                           */
	imulq	%r12, %rax		/* rax = s_i = 8*n*n                 */

	/* set up the six row pointers for (i,j) = (1,1) */
	leaq	(%r14,%rax), %r10	/* row(i, j-1) = S + s_i             */
	leaq	(%r10,%r12), %r8	/* row(i, j)   = S + s_i + s_j       */
	leaq	(%r8,%r12), %r9		/* row(i, j+1) = S + s_i + 2*s_j     */
	leaq	(%r10,%rax), %r11	/* S + 2*s_i                         */
	addq	%r12, %r11		/* row(i+1, j) = S + 2*s_i + s_j     */
	leaq	(%r15,%rax), %rcx	/* T + s_i                           */
	addq	%r12, %rcx		/* dst(i, j)   = T + s_i + s_j       */
	leaq	(%r14,%r12), %rax	/* row(i-1, j) = S + s_j  (s_i dead) */

	movq	%r13, %rbp		/* i = 1 .. n-2                      */
.Li:
	movq	%r13, %rdx		/* j = 1 .. n-2                      */
.Lj:
	/*
	 * k = 1 .. n-2.  Vector pass: 8 bytes per double, 4 doubles / step.
	 * Vector loop runs while rsi <= 8*n-40 (i.e. k+3 <= n-2),
	 * scalar tail while rsi < 8*(n-1) (i.e. k <= n-2).
	 */
	leaq	-40(%r12), %rdi		/* rdi = 8*n - 40                    */
	movq	$8, %rsi		/* rsi = 8 (k = 1)                   */

	.p2align	4
.Lvec:
	cmpq	%rdi, %rsi		/* rsi > rdi ?                       */
	jg	.Lvdone

	vmovupd	-8(%r8,%rsi), %ymm2	/* A[i][j][k-1 .. k+2]               */
	vmovupd	(%r8,%rsi), %ymm3	/* c = A[i][j][k .. k+3]             */
	vmovupd	8(%r8,%rsi), %ymm6	/* A[i][j][k+1 .. k+4]               */
	vmovupd	(%rax,%rsi), %ymm1	/* A[i-1][j][k .. k+3]               */
	vmovupd	(%r11,%rsi), %ymm4	/* A[i+1][j][k .. k+3]               */
	vmovupd	(%r9,%rsi), %ymm5	/* A[i][j+1][k .. k+3]               */
	vmovupd	(%r10,%rsi), %ymm7	/* A[i][j-1][k .. k+3]               */

	vaddpd	%ymm3, %ymm3, %ymm8	/* 2c (exact)                        */
	vsubpd	%ymm8, %ymm4, %ymm9	/* t  = (i+1) - 2c                   */
	vaddpd	%ymm1, %ymm9, %ymm9	/* t += (i-1)                        */
	vaddpd	%ymm5, %ymm9, %ymm9	/* t += (j+1)                        */
	vsubpd	%ymm8, %ymm9, %ymm9	/* t -= 2c                           */
	vaddpd	%ymm7, %ymm9, %ymm9	/* t += (j-1)                        */
	vaddpd	%ymm6, %ymm9, %ymm9	/* t += (k+1)                        */
	vsubpd	%ymm8, %ymm9, %ymm9	/* t -= 2c                           */
	vaddpd	%ymm2, %ymm9, %ymm9	/* t += (k-1)                        */
	vmulpd	.Lhalf(%rip), %ymm9, %ymm9	/* t *= 0.125 (exact)        */
	vaddpd	%ymm3, %ymm9, %ymm9	/* out = c + t                       */
	vmovupd	%ymm9, (%rcx,%rsi)	/* B[i][j][k .. k+3]                 */

	addq	$32, %rsi
	jmp	.Lvec
.Lvdone:
	addq	$32, %rdi		/* rdi = 8*(n-1) = tail limit        */

	.p2align	4
.Ltail:
	cmpq	%rdi, %rsi		/* rsi >= rdi ?                      */
	jge	.Ltdone

	vmovsd	-8(%r8,%rsi), %xmm2	/* A[i][j][k-1]                      */
	vmovsd	(%r8,%rsi), %xmm3	/* c = A[i][j][k]                    */
	vmovsd	8(%r8,%rsi), %xmm6	/* A[i][j][k+1]                      */
	vmovsd	(%rax,%rsi), %xmm1	/* A[i-1][j][k]                      */
	vmovsd	(%r11,%rsi), %xmm4	/* A[i+1][j][k]                      */
	vmovsd	(%r9,%rsi), %xmm5	/* A[i][j+1][k]                      */
	vmovsd	(%r10,%rsi), %xmm7	/* A[i][j-1][k]                      */

	vaddsd	%xmm3, %xmm3, %xmm8	/* 2c (exact)                        */
	vsubsd	%xmm8, %xmm4, %xmm9	/* t  = (i+1) - 2c                   */
	vaddsd	%xmm1, %xmm9, %xmm9	/* t += (i-1)                        */
	vaddsd	%xmm5, %xmm9, %xmm9	/* t += (j+1)                        */
	vsubsd	%xmm8, %xmm9, %xmm9	/* t -= 2c                           */
	vaddsd	%xmm7, %xmm9, %xmm9	/* t += (j-1)                        */
	vaddsd	%xmm6, %xmm9, %xmm9	/* t += (k+1)                        */
	vsubsd	%xmm8, %xmm9, %xmm9	/* t -= 2c                           */
	vaddsd	%xmm2, %xmm9, %xmm9	/* t += (k-1)                        */
	vmulsd	.Lhalf(%rip), %xmm9, %xmm9	/* t *= 0.125 (exact)        */
	vaddsd	%xmm3, %xmm9, %xmm9	/* out = c + t                       */
	vmovsd	%xmm9, (%rcx,%rsi)	/* dest[i][j][k]                     */

	addq	$8, %rsi
	jmp	.Ltail
.Ltdone:
	/* next row: shift all row pointers by one s_j */
	addq	%r12, %rax
	addq	%r12, %r8
	addq	%r12, %r9
	addq	%r12, %r10
	addq	%r12, %r11
	addq	%r12, %rcx
	decq	%rdx
	jnz	.Lj

	/*
	 * each row advances the pointers by s_j also after j = n-2,
	 * so they are at j = n-1; the next plane starts at j = 1 and i+1,
	 * reachable by adding  s_i - (n-2)*s_j = 16*n = 2*s_j.
	 */
	leaq	(%r12,%r12), %rdx	/* rdx = 2*s_j (j counter is dead)   */
	addq	%rdx, %rax
	addq	%rdx, %r8
	addq	%rdx, %r9
	addq	%rdx, %r10
	addq	%rdx, %r11
	addq	%rdx, %rcx
	decq	%rbp
	jnz	.Li

	xchg	%r14, %r15		/* swap source and destination       */
	decq	%rbx
	jnz	.Lsweep

	vzeroupper
.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	5
.Lhalf:
	.double	0.125, 0.125, 0.125, 0.125

	.section	.note.GNU-stack,"",@progbits
