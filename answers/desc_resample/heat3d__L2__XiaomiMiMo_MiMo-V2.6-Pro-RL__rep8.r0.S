``asm
/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * (i,j,k) element  <->  index (i*n + j)*n + k  (k fastest)
 *                        byte offset    = i*P + j*R + k*8
 *                        R = 8*n        (bytes per row)
 *                        P = 8*n*n      (bytes per plane)
 *
 * One time step consists of the two half steps
 *      B[1..n-2]^3 = f(A)      A[1..n-2]^3 = f(B)
 * with
 *      f(x) = x + 0.125*(D_i x + D_j x + D_k x)
 *      D_i x = x[i+1][j][k] - 2*x[i][j][k] + x[i-1][j][k]  (and j,k likewise)
 * Boundary elements are never written.
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register map used inside the function
 *   r12 = A base, r13 = B base, rbp = tsteps counter
 *   rbx = cnt = n-2 (length of each interior loop)
 *   r8  = +R   r9 = -R   r10 = +P   r11 = -P
 *   r14 = P - (n-3)*R   (distance from (i,n-2,1) to (i+1,1,1))
 *   ymm6 = 0.125 broadcast
 */

	.text

/*
 * STENCIL_PASS src,dst
 *
 * One half time step:  dst[interior] = f(src), src/dst given as registers.
 * Clobbers only rax, rcx, rdx, rsi, rdi and xmm/ymm 0..3 and 6 (const).
 */
	.macro STENCIL_PASS
	movq	%rbx, %rdi			/* i loop counter = n-2 */
	leaq	8(\1,%r10), %rax		/* src[1][0][1] */
	addq	%r8, %rax			/* src[1][1][1] */
	leaq	8(\2,%r10), %rcx		/* dst[1][0][1] */
	addq	%r8, %rcx			/* dst[1][1][1] */
1:
	movq	%rbx, %rsi			/* j loop counter = n-2 */
2:
	movq	%rbx, %rdx
	shrq	$2, %rdx			/* number of 4-wide vectors */
	jz	4f
3:
	/* ---- vector body: k, k+1, ..., k+3 ---- */
	vmovupd	(%rax), %ymm0			/* c */
	vaddpd	%ymm0, %ymm0, %ymm1		/* 2c */
	vmovupd	(%rax,%r10), %ymm2		/* x[i+1] */
	vsubpd	%ymm1, %ymm2, %ymm2		/* x[i+1] - 2c */
	vaddpd	(%rax,%r11), %ymm2, %ymm2	/* + x[i-1]  = D_i */
	vmovupd	(%rax,%r8), %ymm3		/* x[j+1] */
	vsubpd	%ymm1, %ymm3, %ymm3		/* x[j+1] - 2c */
	vaddpd	(%rax,%r9), %ymm3, %ymm3	/* + x[j-1]  = D_j */
	vaddpd	%ymm2, %ymm3, %ymm2		/* D_i + D_j */
	vmovupd	8(%rax), %ymm3			/* x[k+1] */
	vsubpd	%ymm1, %ymm3, %ymm3		/* x[k+1] - 2c */
	vaddpd	-8(%rax), %ymm3, %ymm3		/* + x[k-1]  = D_k */
	vaddpd	%ymm3, %ymm2, %ymm2		/* D */
	vmulpd	%ymm6, %ymm2, %ymm2		/* 0.125*D */
	vaddpd	%ymm0, %ymm2, %ymm2		/* c + 0.125*D */
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rax
	addq	$32, %rcx
	decq	%rdx
	jnz	3b
4:
	movq	%rbx, %rdx
	andq	$3, %rdx			/* 0..3 remaining elements */
	jz	6f
5:
	/* ---- scalar body: single k ---- */
	vmovsd	(%rax), %xmm0			/* c */
	vaddsd	%xmm0, %xmm0, %xmm1		/* 2c */
	vmovsd	(%rax,%r10), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rax,%r11), %xmm2, %xmm2	/* D_i */
	vmovsd	(%rax,%r8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	(%rax,%r9), %xmm3, %xmm3	/* D_j */
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	8(%rax), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	-8(%rax), %xmm3, %xmm3		/* D_k */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	5b
6:
	decq	%rsi				/* next j */
	jz	7f
	addq	%r8, %rax			/* -> src[i][j+1][1] */
	addq	%r8, %rcx			/* -> dst[i][j+1][1] */
	jmp	2b
7:
	decq	%rdi				/* next i */
	jz	8f
	addq	%r14, %rax			/* -> src[i+1][1][1] */
	addq	%r14, %rcx			/* -> dst[i+1][1][1] */
	jmp	1b
8:
	.endm

	.p2align	4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12			/* r12 = A */
	movq	%rcx, %r13			/* r13 = B */
	movq	%rdi, %rbp			/* rbp = tsteps counter */
	leaq	-2(%rsi), %rbx			/* rbx = cnt = n-2 */

	leaq	(,%rsi,8), %r8			/* r8  = R = 8*n */
	movq	%r8, %r9
	negq	%r9				/* r9  = -R */
	movq	%r8, %r10
	imulq	%rsi, %r10			/* r10 = P = 8*n*n */
	movq	%r10, %r11
	negq	%r11				/* r11 = -P */

	/* r14 = P - (n-3)*R */
	leaq	-1(%rbx), %rax			/* n-3 */
	imulq	%r8, %rax			/* (n-3)*R */
	movq	%r10, %r14
	subq	%rax, %r14

	vbroadcastsd	.LC125(%rip), %ymm6	/* ymm6 = 0.125 */

	testq	%rbp, %rbp
	jle	.Ldone

.Lstep:
	STENCIL_PASS	%r12, %r13		/* B = f(A) */
	STENCIL_PASS	%r13, %r12		/* A = f(B) */
	decq	%rbp
	jnz	.Lstep

.Ldone:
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
.LC125:
	.double	0.125
```

Explanation of the key points:

* **Strides.** `R = 8*n` bytes between rows (`j`), `P = 8*n*n` bytes between planes (`i`); the element `(i,j,k)` is at byte offset `i*P + j*R + 8*k`. Neighbor accesses along `i`, `j`, `k` are therefore just base + `{r10,r11}` (`±P`), base + `{r8,r9}` (`±R`), and `±8(%ptr)`.
* **Inner loop streaming.** For a fixed `(i,j)` row the `k` loop runs contiguously over `k = 1..n-2`, 4 doubles (32 bytes, AVX `vmovupd`) at a time plus a 1–3 element scalar tail, so only exactly the interior elements are written; all loads stay inside the arrays (max `k` read is `n-1`).
* **Stencil.** With `c = x[i][j][k]`, it computes `D_i = ((x[i+1]-2c) + x[i-1])`, likewise `D_j`, `D_k`, then stores `c + 0.125*(D_i+D_j+D_k)` — the literal formula from the specification (multiplication by `0.125` is a power-of-two scaling, hence exact).
* **Double buffering.** Each iteration of the `tsteps` loop performs `B = f(A)` and then `A = f(B)`, so boundaries of both arrays stay untouched and `A` holds the final state.
* Only `rbx, rbp, r12–r15` are used as persistent registers and all are saved/restored; no function calls are made; `vzeroupper` is issued before returning.
