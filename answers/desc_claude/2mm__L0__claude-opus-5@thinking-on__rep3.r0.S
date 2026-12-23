/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp, r9 = A
 *   stack: B, C, D
 */

	.text

/* ------------------------------------------------------------------ */
/* row[0..limit) = 0.0        (limit is a byte count, clobbers rax,r12) */
/* ------------------------------------------------------------------ */
.macro ZEROROW dst, limit
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	movq	\limit, %r12
	subq	$64, %r12
	jmp	2f
1:	vmovupd	%ymm0, (\dst,%rax)
	vmovupd	%ymm0, 32(\dst,%rax)
	addq	$64, %rax
2:	cmpq	%r12, %rax
	jle	1b
	addq	$32, %r12
	cmpq	%r12, %rax
	jg	3f
	vmovupd	%ymm0, (\dst,%rax)
	addq	$32, %rax
3:	cmpq	\limit, %rax
	jge	5f
4:	vmovsd	%xmm0, (\dst,%rax)
	addq	$8, %rax
	cmpq	\limit, %rax
	jl	4b
5:
.endm

/* ------------------------------------------------------------------ */
/* row[0..limit) *= bc        (clobbers rax, r12, ymm1, ymm2)          */
/* ------------------------------------------------------------------ */
.macro SCALEROW dst, limit, bc, bcs
	xorq	%rax, %rax
	movq	\limit, %r12
	subq	$64, %r12
	jmp	2f
1:	vmulpd	(\dst,%rax), \bc, %ymm1
	vmulpd	32(\dst,%rax), \bc, %ymm2
	vmovupd	%ymm1, (\dst,%rax)
	vmovupd	%ymm2, 32(\dst,%rax)
	addq	$64, %rax
2:	cmpq	%r12, %rax
	jle	1b
	addq	$32, %r12
	cmpq	%r12, %rax
	jg	3f
	vmulpd	(\dst,%rax), \bc, %ymm1
	vmovupd	%ymm1, (\dst,%rax)
	addq	$32, %rax
3:	cmpq	\limit, %rax
	jge	5f
4:	vmulsd	(\dst,%rax), \bcs, %xmm1
	vmovsd	%xmm1, (\dst,%rax)
	addq	$8, %rax
	cmpq	\limit, %rax
	jl	4b
5:
.endm

/* ------------------------------------------------------------------ */
/* dst[0..limit) += bc * src[0..limit)   (clobbers rax, r12, ymm1,2)  */
/* ------------------------------------------------------------------ */
.macro VAXPY dst, src, limit, bc, bcs
	xorq	%rax, %rax
	movq	\limit, %r12
	subq	$64, %r12
	jmp	2f
1:	vmulpd	(\src,%rax), \bc, %ymm1
	vmulpd	32(\src,%rax), \bc, %ymm2
	vaddpd	(\dst,%rax), %ymm1, %ymm1
	vaddpd	32(\dst,%rax), %ymm2, %ymm2
	vmovupd	%ymm1, (\dst,%rax)
	vmovupd	%ymm2, 32(\dst,%rax)
	addq	$64, %rax
2:	cmpq	%r12, %rax
	jle	1b
	addq	$32, %r12
	cmpq	%r12, %rax
	jg	3f
	vmulpd	(\src,%rax), \bc, %ymm1
	vaddpd	(\dst,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (\dst,%rax)
	addq	$32, %rax
3:	cmpq	\limit, %rax
	jge	5f
4:	vmovsd	(\src,%rax), %xmm1
	vmulsd	\bcs, %xmm1, %xmm1
	vaddsd	(\dst,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (\dst,%rax)
	addq	$8, %rax
	cmpq	\limit, %rax
	jl	4b
5:
.endm

	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* stack args: ret at 48(%rsp) after the six pushes */
	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %rbx		/* D */
	subq	$96, %rsp

	movq	%rsi, 0(%rsp)		/* nj  */
	movq	%rdx, 8(%rsp)		/* nk  */
	movq	%rcx, 16(%rsp)		/* nl  */
	movq	%r10, 24(%rsp)		/* B   */
	movq	%r11, 32(%rsp)		/* C   */
	movq	%rbx, 40(%rsp)		/* D   */
	movq	%rdi, 48(%rsp)		/* ni  */
	movq	%r8,  56(%rsp)		/* tmp */
	movq	%r9,  64(%rsp)		/* A   */

	vbroadcastsd %xmm0, %ymm14	/* alpha */
	vbroadcastsd %xmm1, %ymm15	/* beta  */

/* ================= phase 1: tmp = alpha * A * B ==================== */
	movq	48(%rsp), %rdx		/* i counter = ni (>=1)   */
	movq	56(%rsp), %rdi		/* tmp row pointer        */
	movq	64(%rsp), %rsi		/* A element pointer      */
	movq	0(%rsp), %rcx
	shlq	$3, %rcx		/* nj*8 = tmp row bytes   */
.L1_i:
	ZEROROW	%rdi, %rcx
	movq	8(%rsp), %r9		/* k counter = nk (>=1)   */
	movq	24(%rsp), %r8		/* B row pointer (k = 0)  */
.L1_k:
	vbroadcastsd (%rsi), %ymm13		/* A[i*nk+k]          */
	vmulpd	%ymm14, %ymm13, %ymm13		/* alpha * A[i*nk+k]  */
	VAXPY	%rdi, %r8, %rcx, %ymm13, %xmm13
	addq	$8, %rsi		/* next A element         */
	addq	%rcx, %r8		/* next B row (stride nj) */
	decq	%r9
	jnz	.L1_k
	addq	%rcx, %rdi		/* next tmp row           */
	decq	%rdx			/* rsi already at A row+1 */
	jnz	.L1_i

/* ============ phase 2: D = beta * D + tmp * C ====================== */
	movq	48(%rsp), %rdx		/* i counter = ni         */
	movq	40(%rsp), %rdi		/* D row pointer          */
	movq	56(%rsp), %rsi		/* tmp row pointer        */
	movq	16(%rsp), %rcx
	shlq	$3, %rcx		/* nl*8 = D/C row bytes   */
	movq	0(%rsp), %r14
	shlq	$3, %r14		/* nj*8 = tmp row bytes   */
.L2_i:
	SCALEROW %rdi, %rcx, %ymm15, %xmm15
	movq	0(%rsp), %r9		/* k counter = nj (>=1)   */
	movq	32(%rsp), %r8		/* C row pointer (k = 0)  */
	movq	%rsi, %r13		/* &tmp[i*nj]             */
.L2_k:
	vbroadcastsd (%r13), %ymm13	/* tmp[i*nj+k]            */
	VAXPY	%rdi, %r8, %rcx, %ymm13, %xmm13
	addq	$8, %r13
	addq	%rcx, %r8		/* next C row (stride nl) */
	decq	%r9
	jnz	.L2_k
	addq	%rcx, %rdi		/* next D row             */
	addq	%r14, %rsi		/* next tmp row           */
	decq	%rdx
	jnz	.L2_i

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
