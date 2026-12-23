	.file	"heat3d.S"

	.section	.note.GNU-stack,"",@progbits

	.section	.rodata
	.align	8
.Lc125:
	.double	0.125

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ------------------------------------------------------------
	 *  Register map (long lived):
	 *    rbx = src      current sweep's source base (A, then B, ...)
	 *    r10 = delta    dst - src  (a store goes to q + delta)
	 *    r13 = P = 8*n        j stride
	 *    r12 = -P
	 *    r14 = S = 8*n*n      i stride
	 *    rbp = -S
	 *    r15 = sweep counter  = 2*tsteps
	 *    rsi = n
	 * ----------------------------------------------------------- */
	testq	%rdi, %rdi		/* tsteps <= 0  -> nothing to do */
	jle	.Lreturn
	cmpq	$2, %rsi		/* n  <  3     -> no interior points */
	jle	.Lreturn

	movq	%rdx, %rbx		/* src = A */
	movq	%rcx, %r10
	subq	%rdx, %r10		/* delta = B - A */

	movq	%rsi, %r13
	shlq	$3, %r13		/* P = 8*n */
	movq	%rsi, %rax
	imulq	%rax, %rax		/* n*n */
	shlq	$3, %rax
	movq	%rax, %r14		/* S = 8*n*n */

	movq	%r13, %r12
	negq	%r12			/* -P */
	movq	%r14, %rbp
	negq	%rbp			/* -S */

	leaq	(%rdi,%rdi), %r15	/* 2*tsteps sweeps */
	vbroadcastsd .Lc125(%rip), %ymm15

	.p2align 4
.Lsweep:				/* ---- one full interior sweep ---- */
	leaq	(%rbx,%r14), %r8	/* r8  = p_i = src + S        (i = 1) */
	movq	%rsi, %rdi
	subq	$2, %rdi		/* rdi = n-2  (i iterations) */

	.p2align 4
.Li_loop:
	leaq	(%r8,%r13), %r11	/* r11 = p_j = p_i + P        (j = 1) */
	movq	%rsi, %r9
	subq	$2, %r9			/* r9  = n-2  (j iterations) */

	.p2align 4
.Lj_loop:
	leaq	8(%r11), %rax		/* rax = q = p_j + 8          (k = 1) */
	movq	%rsi, %rdx
	subq	$2, %rdx
	andq	$-4, %rdx		/* v_cnt = (n-2) & ~3 */
	leaq	(%rax,%rdx,8), %rcx	/* rcx = vec_end = q + 8*v_cnt */
	leaq	(%r11,%r13), %rdx	/* p_j + 8*n */
	subq	$8, %rdx		/* rdx = row_end = p_j + 8*(n-1) */

	/* ---------------- vectorised k loop: 4 points per pass ---------------- */
	.p2align 4
.Lvec:
	cmpq	%rcx, %rax
	jae	.Lvec_done

	vmovupd	(%rax),      %ymm0	/* C          (k..k+3) */
	vmovupd	8(%rax),     %ymm1	/* k+1        */
	vmovupd	-8(%rax),    %ymm2	/* k-1        */
	vmovupd	(%rax,%r14), %ymm3	/* i+1        */
	vmovupd	(%rax,%rbp), %ymm4	/* i-1        */
	vmovupd	(%rax,%r13), %ymm5	/* j+1        */
	vmovupd	(%rax,%r12), %ymm6	/* j-1        */

	vaddpd	%ymm0, %ymm0, %ymm7		/* 2*C (exact) */

	vsubpd	%ymm7, %ymm3, %ymm8		/* i+1 - 2C */
	vaddpd	%ymm4, %ymm8, %ymm8		/*       + i-1 */
	vmulpd	%ymm15, %ymm8, %ymm8		/* Ti */

	vsubpd	%ymm7, %ymm5, %ymm9		/* j+1 - 2C */
	vaddpd	%ymm6, %ymm9, %ymm9		/*       + j-1 */
	vmulpd	%ymm15, %ymm9, %ymm9		/* Tj */

	vsubpd	%ymm7, %ymm1, %ymm10		/* k+1 - 2C */
	vaddpd	%ymm2, %ymm10, %ymm10		/*       + k-1 */
	vmulpd	%ymm15, %ymm10, %ymm10		/* Tk */

	vaddpd	%ymm8,  %ymm0, %ymm0		/* C + Ti */
	vaddpd	%ymm9,  %ymm0, %ymm0		/*    + Tj */
	vaddpd	%ymm10, %ymm0, %ymm0		/*    + Tk */

	vmovupd	%ymm0, (%rax,%r10)		/* dst = q + delta */
	addq	$32, %rax
	jmp	.Lvec
.Lvec_done:

	/* ---------------- scalar tail: (n-2) & 3 points ---------------- */
	.p2align 4
.Ltail:
	cmpq	%rdx, %rax
	jae	.Ltail_done

	vmovsd	(%rax),      %xmm0	/* C */
	vmovsd	8(%rax),     %xmm1	/* k+1 */
	vmovsd	-8(%rax),    %xmm2	/* k-1 */
	vmovsd	(%rax,%r14), %xmm3	/* i+1 */
	vmovsd	(%rax,%rbp), %xmm4	/* i-1 */
	vmovsd	(%rax,%r13), %xmm5	/* j+1 */
	vmovsd	(%rax,%r12), %xmm6	/* j-1 */

	vaddsd	%xmm0, %xmm0, %xmm7		/* 2*C */

	vsubsd	%xmm7, %xmm3, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8		/* Ti */

	vsubsd	%xmm7, %xmm5, %xmm9
	vaddsd	%xmm6, %xmm9, %xmm9
	vmulsd	%xmm15, %xmm9, %xmm9		/* Tj */

	vsubsd	%xmm7, %xmm1, %xmm10
	vaddsd	%xmm2, %xmm10, %xmm10
	vmulsd	%xmm15, %xmm10, %xmm10		/* Tk */

	vaddsd	%xmm8,  %xmm0, %xmm0		/* C  + Ti */
	vaddsd	%xmm9,  %xmm0, %xmm0		/*    + Tj */
	vaddsd	%xmm10, %xmm0, %xmm0		/*    + Tk */

	vmovsd	%xmm0, (%rax,%r10)
	addq	$8, %rax
	jmp	.Ltail
.Ltail_done:

	addq	%r13, %r11		/* p_j += P */
	decq	%r9
	jnz	.Lj_loop

	addq	%r14, %r8		/* p_i += S */
	decq	%rdi
	jnz	.Li_loop

	addq	%r10, %rbx		/* src  += delta  ->  src = old dst */
	negq	%r10			/* delta = -delta                      */
	decq	%r15
	jnz	.Lsweep

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	heat3d, .-heat3d
