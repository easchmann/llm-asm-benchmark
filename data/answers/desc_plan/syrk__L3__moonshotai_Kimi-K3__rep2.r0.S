/* syrk: lower-triangle rank-k update
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
 *
 * Computes, for 0 <= j <= i < n:
 *     C[i*n+j] = alpha * dot(A row i, A row j, length m) + beta * C[i*n+j]
 * Upper triangle of C is never touched.
 *
 * Strategy: vectorize the dot product over k with 256-bit AVX (4 doubles,
 * unaligned loads), scalar VEX tail for m % 4, then alpha/beta applied
 * once per output element with scalar ops.
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r14

	movq	%rdi, %r14		/* r14 = n                        */
	leaq	(,%rdi,8), %rbp		/* rbp = 8*n = C row stride       */
	leaq	(,%rsi,8), %r12		/* r12 = 8*m = A row stride/len   */
	movq	%r12, %rdi
	andq	$-32, %rdi		/* rdi = 8*(m rounded down to x4) */
	movq	%rcx, %r9		/* r9  = A base                   */
	xorl	%ebx, %ebx		/* rbx = i = 0                    */
	movq	%rcx, %r10		/* r10 = &A[i][0]                 */
	movq	%rdx, %r11		/* r11 = &C[i][0]                 */
	/* xmm0 = alpha, xmm1 = beta preserved throughout            */
	/* n >= 1, so enter the outer do-while directly              */

.Louter_i:
	movq	%r9, %rax		/* rax = &A[j][0], j = 0          */
	movq	%r11, %rdx		/* rdx = &C[i][j],  j = 0         */

	/* middle do-while: j runs 0..i  (i >= 0, so always 1+ trips) */
.Lmiddle_j:
	vxorpd	%ymm2, %ymm2, %ymm2	/* 4-lane accumulator = 0         */
	xorl	%esi, %esi		/* rsi = 8*k byte offset          */

	/* vector k-loop: floor(m/4) iterations of 4 doubles          */
.Lvec_k:
	cmpq	%rdi, %rsi
	jae	.Lvec_done
	vmovupd	(%r10,%rsi), %ymm3	/* A[i][k..k+3]                   */
	vmulpd	(%rax,%rsi), %ymm3, %ymm3 /* times A[j][k..k+3]          */
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$32, %rsi
	jmp	.Lvec_k
.Lvec_done:

	/* horizontal sum of ymm2 into low double of xmm2            */
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	/* scalar tail: m % 4 iterations                              */
.Ltail_k:
	cmpq	%r12, %rsi
	jae	.Ltail_done
	vmovsd	(%r10,%rsi), %xmm3	/* A[i][k]                        */
	vmulsd	(%rax,%rsi), %xmm3, %xmm3 /* times A[j][k]              */
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %rsi
	jmp	.Ltail_k
.Ltail_done:

	/* C[i][j] = alpha*dot + beta*C[i][j]; store once            */
	vmulsd	%xmm0, %xmm2, %xmm3
	vmovsd	(%rdx), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx)

	addq	%r12, %rax		/* j++: next A row                */
	addq	$8, %rdx		/* j++: next C element            */
	cmpq	%r10, %rax		/* repeat while j <= i            */
	jbe	.Lmiddle_j

	addq	%r12, %r10		/* i++: next A row                */
	addq	%rbp, %r11		/* i++: next C row                */
	addq	$1, %rbx
	cmpq	%r14, %rbx
	jb	.Louter_i

	vzeroupper
	popq	%r14
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
