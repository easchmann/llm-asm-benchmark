/*
 * trmm: B := alpha * L * B   (in place, L unit lower triangular from A)
 *
 *   for (i = 0; i < m; i++)
 *       for (j = 0; j < n; j++) {
 *           for (k = i + 1; k < m; k++)
 *               B[i*n+j] += A[k*m+i] * B[k*n+j];
 *           B[i*n+j] = alpha * B[i*n+j];
 *       }
 *
 * Since only rows k > i (still untouched) feed row i, each row is computed as
 *      row_i := alpha * ( row_i + sum_{k=i+1..m-1} A[k,i] * row_k )
 * so the innermost loop over j is contiguous in both A- and B-rows and is
 * vectorised with AVX (256 bit).  Multiplication and addition are kept as
 * separate vmulpd/vaddpd operations so the result is bitwise identical to the
 * C reference (no FMA, same left-to-right summation order over k).
 *
 * System V AMD64 ABI:  rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 */

	.text
	.globl trmm
	.type trmm, @function
	.p2align 4
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp

	/* ---- setup ------------------------------------------------------ */
	leaq	(,%rsi,8), %rbx		/* sB     = 8*n  (row stride of B)      */
	movq	%rbx, %r13
	andq	$-32, %r13		/* vLen   = 8*(n & ~3)                 */
	andq	$3, %rsi		/* tailCnt= n & 3   (0..3)             */
	leaq	(,%rdi,8), %r12		/* sA     = 8*m  (col stride of A)     */
	imulq	%rbx, %rdi		/* 8*m*n  (m not needed any more)      */
	leaq	(%rcx,%rdi), %r14	/* BEnd   = B + 8*m*n                  */
	movq	%rcx, %r15		/* rowi   = &B[0][0]                   */
	leaq	(%rdx,%r12), %rbp	/* pAstart= &A[i+1][i], i = 0          */
	vbroadcastsd %xmm0, %ymm4	/* alpha in all 4 lanes               */

	/* ---- outer loop over rows i ------------------------------------- */
	.p2align 4
outer:
	cmpq	%r14, %r15		/* rowi == BEnd => all rows done       */
	je	.Ldone
	leaq	(%r15,%rbx), %rcx	/* rowk = &B[i+1][0]                   */
	movq	%rbp, %rdx		/* pA   = &A[i+1][i]                   */
	cmpq	%r14, %rcx
	je	.Lscale			/* i == m-1: inner k loop is empty     */

	/* ---- inner loop over k = i+1 .. m-1 (AXPY over a whole row) ------ */
	.p2align 4
.Lk:
	vmovsd	(%rdx), %xmm5		/* a = A[k][i]                         */
	vbroadcastsd %xmm5, %ymm2	/* a broadcast to 4 lanes              */
	movq	%r15, %r8		/* dp = rowi                           */
	movq	%rcx, %r9		/* sp = rowk                           */
	movq	%r13, %rdi		/* cnt = vLen                          */

	cmpq	$64, %rdi
	jb	.Lvec1			/* less than 2 vectors: go to 1× loop  */
	.p2align 4
.Lvec2:					/* 2× unrolled AVX loop                */
	vmovupd	(%r8), %ymm0
	vmovupd	32(%r8), %ymm3
	vmovupd	(%r9), %ymm1
	vmovupd	32(%r9), %ymm6
	vmulpd	%ymm2, %ymm1, %ymm1	/* a * rowk chunk                      */
	vmulpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm1, %ymm0, %ymm0	/* rowi chunk += ...                   */
	vaddpd	%ymm6, %ymm3, %ymm3
	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm3, 32(%r8)
	addq	$64, %r8
	addq	$64, %r9
	subq	$64, %rdi
	cmpq	$64, %rdi
	jae	.Lvec2

.Lvec1:
	testq	%rdi, %rdi
	jz	.Lvtail			/* cnt == 0: only tail left            */
	.p2align 4
.Lvec1loop:				/* single AVX loop (cnt is 32 or 0)    */
	vmovupd	(%r8), %ymm0
	vmovupd	(%r9), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %r8
	addq	$32, %r9
	subq	$32, %rdi
	jnz	.Lvec1loop

	/* ---- tail: n mod 4 elements (0..3), never past the end of a row -- */
.Lvtail:
	testq	$2, %rsi
	jz	.Lvtail1
	vmovupd	(%r8), %xmm0		/* 2-element chunk                     */
	vmovupd	(%r9), %xmm1
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%r8)
	testq	$1, %rsi
	jz	.Lknext
	vmovsd	16(%r8), %xmm0		/* plus 1 scalar (n mod 4 == 3)        */
	vmovsd	16(%r9), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, 16(%r8)
	jmp	.Lknext
.Lvtail1:
	testq	$1, %rsi
	jz	.Lknext
	vmovsd	(%r8), %xmm0		/* single scalar (n mod 4 == 1)        */
	vmovsd	(%r9), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

.Lknext:
	addq	%rbx, %rcx		/* rowk += sB  (next row of B)         */
	addq	%r12, %rdx		/* pA   += sA  (next row of A)         */
	cmpq	%r14, %rcx
	jne	.Lk

	/* ---- scaling of row i by alpha ---------------------------------- */
	.p2align 4
.Lscale:
	movq	%r15, %r8		/* dp = rowi                           */
	movq	%r13, %rdi		/* cnt = vLen                          */
	cmpq	$64, %rdi
	jb	.Lsvec1
	.p2align 4
.Lsvec2:
	vmovupd	(%r8), %ymm0
	vmovupd	32(%r8), %ymm3
	vmulpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm3, 32(%r8)
	addq	$64, %r8
	subq	$64, %rdi
	cmpq	$64, %rdi
	jae	.Lsvec2
.Lsvec1:
	testq	%rdi, %rdi
	jz	.Lstail
	.p2align 4
.Lsvec1loop:
	vmovupd	(%r8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %r8
	subq	$32, %rdi
	jnz	.Lsvec1loop

.Lstail:
	testq	$2, %rsi
	jz	.Lstail1
	vmovupd	(%r8), %xmm0
	vmulpd	%xmm4, %xmm0, %xmm0
	vmovupd	%xmm0, (%r8)
	testq	$1, %rsi
	jz	.Lrowdone
	vmovsd	16(%r8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 16(%r8)
	jmp	.Lrowdone
.Lstail1:
	testq	$1, %rsi
	jz	.Lrowdone
	vmovsd	(%r8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

.Lrowdone:
	addq	%rbx, %r15		/* rowi    += sB                       */
	addq	%r12, %rbp		/* pAstart += sA + 8  (= sA*(m+1) step)*/
	addq	$8, %rbp
	jmp	outer

	/* ---- epilogue --------------------------------------------------- */
.Ldone:
	vzeroupper
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
