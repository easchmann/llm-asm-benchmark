/* 2mm kernel:  tmp = alpha*A*B ;  D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV:  rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
 *        r8=tmp r9=A  16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

	.text
	.globl	mm2
	.type	mm2, @function

/* ------------------------------------------------------------------ */
/* SCALEROW p, c, m :  m==0 -> row of c doubles at p is zeroed        */
/*                     m==1 -> row is multiplied by ymm14 (beta)      */
/* clobbers: rax, r11, ymm0, ymm1                                     */
/* ------------------------------------------------------------------ */
.macro SCALEROW p, c, m
	xorl	%eax, %eax
	movq	\c, %r11
	shlq	$3, %r11		/* total bytes */
.if \m == 0
	vxorpd	%xmm0, %xmm0, %xmm0
.endif
	subq	$32, %r11
	cmpq	%r11, %rax
	jg	12f
11:
.if \m == 0
	vmovupd	%ymm0, (\p,%rax)
.else
	vmulpd	(\p,%rax), %ymm14, %ymm1
	vmovupd	%ymm1, (\p,%rax)
.endif
	addq	$32, %rax
	cmpq	%r11, %rax
	jle	11b
12:
	addq	$32, %r11
	cmpq	%r11, %rax
	jge	14f
13:
.if \m == 0
	vmovsd	%xmm0, (\p,%rax)
.else
	vmulsd	(\p,%rax), %xmm14, %xmm1
	vmovsd	%xmm1, (\p,%rax)
.endif
	addq	$8, %rax
	cmpq	%r11, %rax
	jl	13b
14:
.endm

/* ------------------------------------------------------------------ */
/* ACCROW d, s, c, sc, scx :  d[j] += sc * s[j]  for j = 0..c-1       */
/* clobbers: rax, r11, ymm0, ymm1                                     */
/* ------------------------------------------------------------------ */
.macro ACCROW d, s, c, sc, scx
	xorl	%eax, %eax
	movq	\c, %r11
	shlq	$3, %r11
	subq	$64, %r11
	cmpq	%r11, %rax
	jg	22f
21:
	vmulpd	(\s,%rax), \sc, %ymm0
	vmulpd	32(\s,%rax), \sc, %ymm1
	vaddpd	(\d,%rax), %ymm0, %ymm0
	vaddpd	32(\d,%rax), %ymm1, %ymm1
	vmovupd	%ymm0, (\d,%rax)
	vmovupd	%ymm1, 32(\d,%rax)
	addq	$64, %rax
	cmpq	%r11, %rax
	jle	21b
22:
	addq	$32, %r11
	cmpq	%r11, %rax
	jg	23f
	vmulpd	(\s,%rax), \sc, %ymm0
	vaddpd	(\d,%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (\d,%rax)
	addq	$32, %rax
23:
	addq	$32, %r11
	cmpq	%r11, %rax
	jge	25f
24:
	vmulsd	(\s,%rax), \scx, %xmm0
	vaddsd	(\d,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (\d,%rax)
	addq	$8, %rax
	cmpq	%r11, %rax
	jl	24b
25:
.endm

/* ------------------------------------------------------------------ */
/* PHASE szm, usc                                                      */
/*   dst(M x N) = scale(dst) + src1(M x K) * src2(K x N)               */
/*   szm : 0 -> dst rows zeroed first, 1 -> dst rows *= ymm14          */
/*   usc : 1 -> src1 elements are pre-multiplied by ymm15              */
/*                                                                     */
/*   on entry: r13 = dst base, r14 = src1 base, r10 = src2 base        */
/*             -56(%rbp)=M  -64(%rbp)=K  -72(%rbp)=N                   */
/*             -80(%rbp)=src1 row stride in bytes (K*8)                */
/*   dst/src2 row stride = N*8                                         */
/* ------------------------------------------------------------------ */
.macro PHASE szm, usc
	movq	-72(%rbp), %rcx
	shlq	$3, %rcx		/* rcx = N*8 */
	movq	-56(%rbp), %r12		/* row counter */
	cmpq	$4, %r12
	jb	47f

/* ---------------- 4 rows at a time ---------------- */
40:
	movq	-72(%rbp), %rsi
	SCALEROW %r13, %rsi, \szm
	leaq	(%r13,%rcx), %rdi
	SCALEROW %rdi, %rsi, \szm
	addq	%rcx, %rdi
	SCALEROW %rdi, %rsi, \szm
	addq	%rcx, %rdi
	SCALEROW %rdi, %rsi, \szm

	movq	-64(%rbp), %rdx		/* k counter */
	movq	%r10, %r15		/* src2 row pointer */
	movq	%r14, %rbx		/* &src1[i][k] */
46:
	movq	-80(%rbp), %r8		/* src1 row stride */
	vbroadcastsd (%rbx), %ymm4
	vbroadcastsd (%rbx,%r8), %ymm5
	vbroadcastsd (%rbx,%r8,2), %ymm6
	leaq	(%rbx,%r8,2), %rax
	vbroadcastsd (%rax,%r8), %ymm7
.if \usc
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7
.endif
	movq	-72(%rbp), %rsi
	movq	%rsi, %r11
	andq	$-8, %r11
	shlq	$3, %r11
	addq	%r13, %r11		/* limit for 8-wide loop */
	leaq	(%r13,%rsi,8), %rsi	/* end of row 0 */
	movq	%r13, %rax		/* p = dst row 0 */
	leaq	(%r13,%rcx,2), %rdi	/* q = dst row 2 */
	movq	%r15, %r8		/* s = src2 */
	cmpq	%r11, %rax
	jae	42f
41:
	vmovupd	(%r8), %ymm2
	vmovupd	32(%r8), %ymm3

	vmulpd	%ymm2, %ymm4, %ymm0
	vmulpd	%ymm3, %ymm4, %ymm1
	vaddpd	(%rax), %ymm0, %ymm0
	vaddpd	32(%rax), %ymm1, %ymm1
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)

	vmulpd	%ymm2, %ymm5, %ymm8
	vmulpd	%ymm3, %ymm5, %ymm9
	vaddpd	(%rax,%rcx), %ymm8, %ymm8
	vaddpd	32(%rax,%rcx), %ymm9, %ymm9
	vmovupd	%ymm8, (%rax,%rcx)
	vmovupd	%ymm9, 32(%rax,%rcx)

	vmulpd	%ymm2, %ymm6, %ymm10
	vmulpd	%ymm3, %ymm6, %ymm11
	vaddpd	(%rdi), %ymm10, %ymm10
	vaddpd	32(%rdi), %ymm11, %ymm11
	vmovupd	%ymm10, (%rdi)
	vmovupd	%ymm11, 32(%rdi)

	vmulpd	%ymm2, %ymm7, %ymm12
	vmulpd	%ymm3, %ymm7, %ymm13
	vaddpd	(%rdi,%rcx), %ymm12, %ymm12
	vaddpd	32(%rdi,%rcx), %ymm13, %ymm13
	vmovupd	%ymm12, (%rdi,%rcx)
	vmovupd	%ymm13, 32(%rdi,%rcx)

	addq	$64, %rax
	addq	$64, %rdi
	addq	$64, %r8
	cmpq	%r11, %rax
	jb	41b
42:
	movq	%rsi, %r11
	subq	$32, %r11
	cmpq	%r11, %rax
	ja	43f
	vmovupd	(%r8), %ymm2
	vmulpd	%ymm2, %ymm4, %ymm0
	vaddpd	(%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	vmulpd	%ymm2, %ymm5, %ymm1
	vaddpd	(%rax,%rcx), %ymm1, %ymm1
	vmovupd	%ymm1, (%rax,%rcx)
	vmulpd	%ymm2, %ymm6, %ymm8
	vaddpd	(%rdi), %ymm8, %ymm8
	vmovupd	%ymm8, (%rdi)
	vmulpd	%ymm2, %ymm7, %ymm9
	vaddpd	(%rdi,%rcx), %ymm9, %ymm9
	vmovupd	%ymm9, (%rdi,%rcx)
	addq	$32, %rax
	addq	$32, %rdi
	addq	$32, %r8
43:
	cmpq	%rsi, %rax
	jae	45f
44:
	vmovsd	(%r8), %xmm2
	vmulsd	%xmm2, %xmm4, %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	vmulsd	%xmm2, %xmm5, %xmm1
	vaddsd	(%rax,%rcx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%rcx)
	vmulsd	%xmm2, %xmm6, %xmm8
	vaddsd	(%rdi), %xmm8, %xmm8
	vmovsd	%xmm8, (%rdi)
	vmulsd	%xmm2, %xmm7, %xmm9
	vaddsd	(%rdi,%rcx), %xmm9, %xmm9
	vmovsd	%xmm9, (%rdi,%rcx)
	addq	$8, %rax
	addq	$8, %rdi
	addq	$8, %r8
	cmpq	%rsi, %rax
	jb	44b
45:
	addq	%rcx, %r15		/* next src2 row */
	addq	$8, %rbx		/* next src1 column */
	decq	%rdx
	jnz	46b

	leaq	(%r13,%rcx,4), %r13	/* dst += 4 rows */
	movq	-80(%rbp), %r8
	leaq	(%r14,%r8,4), %r14	/* src1 += 4 rows */
	subq	$4, %r12
	cmpq	$4, %r12
	jae	40b

/* ---------------- leftover rows, one at a time ---------------- */
47:
	testq	%r12, %r12
	jz	50f
48:
	movq	-72(%rbp), %rsi
	SCALEROW %r13, %rsi, \szm
	movq	-64(%rbp), %rdx
	movq	%r10, %r15
	movq	%r14, %rbx
49:
	vbroadcastsd (%rbx), %ymm4
.if \usc
	vmulpd	%ymm15, %ymm4, %ymm4
.endif
	movq	-72(%rbp), %rsi
	ACCROW	%r13, %r15, %rsi, %ymm4, %xmm4
	addq	%rcx, %r15
	addq	$8, %rbx
	decq	%rdx
	jnz	49b
	addq	%rcx, %r13
	movq	-80(%rbp), %r8
	addq	%r8, %r14
	decq	%r12
	jnz	48b
50:
.endm

/* ------------------------------------------------------------------ */
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx			/* saved at -8(%rbp)  */
	pushq	%r12			/* saved at -16(%rbp) */
	pushq	%r13			/* saved at -24(%rbp) */
	pushq	%r14			/* saved at -32(%rbp) */
	pushq	%r15			/* saved at -40(%rbp) */
	subq	$72, %rsp		/* scratch: -56 .. -112 */

	/* ---- stash sizes ---- */
	movq	%rdi, -56(%rbp)		/* M  = ni            */
	movq	%rdx, -64(%rbp)		/* K  = nk            */
	movq	%rsi, -72(%rbp)		/* N  = nj            */
	leaq	0(,%rdx,8), %rax
	movq	%rax, -80(%rbp)		/* src1 stride = nk*8 */
	movq	%rsi, -88(%rbp)		/* nj                 */
	movq	%rcx, -96(%rbp)		/* nl                 */
	movq	%r8, -104(%rbp)		/* tmp                */

	vbroadcastsd %xmm1, %ymm14	/* beta  */
	vbroadcastsd %xmm0, %ymm15	/* alpha */

	/* ---------- phase 1 : tmp = alpha * A * B ---------- */
	movq	%r8, %r13		/* dst  = tmp */
	movq	%r9, %r14		/* src1 = A   */
	movq	16(%rbp), %r10		/* src2 = B   */
	PHASE	0, 1

	/* ---------- phase 2 : D = beta*D + tmp * C ---------- */
	movq	-88(%rbp), %rax		/* nj */
	movq	%rax, -64(%rbp)		/* K = nj */
	shlq	$3, %rax
	movq	%rax, -80(%rbp)		/* src1 stride = nj*8 */
	movq	-96(%rbp), %rax
	movq	%rax, -72(%rbp)		/* N = nl */
	movq	32(%rbp), %r13		/* dst  = D   */
	movq	-104(%rbp), %r14	/* src1 = tmp */
	movq	24(%rbp), %r10		/* src2 = C   */
	PHASE	1, 0

	vzeroupper
	movq	-8(%rbp),  %rbx
	movq	-16(%rbp), %r12
	movq	-24(%rbp), %r13
	movq	-32(%rbp), %r14
	movq	-40(%rbp), %r15
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
