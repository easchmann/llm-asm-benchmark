/* mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *   tmp = alpha * A * B      (ni x nk) * (nk x nj)  -> (ni x nj)
 *   D   = beta  * D + tmp * C
 *
 * Row-major storage;  x86-64 System V, GNU assembler (AT&T), AVX only.
 */
	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	/* ---------- prologue / argument save area ---------- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$88, %rsp

	movq	%rdi,  0(%rsp)		/* ni */
	movq	%rsi,  8(%rsp)		/* nj */
	movq	%rdx, 16(%rsp)		/* nk */
	movq	%rcx, 24(%rsp)		/* nl */
	movsd	%xmm0, 32(%rsp)		/* alpha */
	movsd	%xmm1, 40(%rsp)		/* beta  */
	movq	%r8,  48(%rsp)		/* tmp   */
	movq	%r9,  56(%rsp)		/* A     */
	movq	144(%rsp), %rax
	movq	%rax, 64(%rsp)		/* B     */
	movq	152(%rsp), %rax
	movq	%rax, 72(%rsp)		/* C     */
	movq	160(%rsp), %rax
	movq	%rax, 80(%rsp)		/* D     */

	/* ==========================================================
	 * stage 1:  tmp = alpha * A * B
	 *   for each row i, sweep the columns of tmp in blocks of
	 *   16 / 4 / 1, accumulating over k in vector registers.
	 * ========================================================== */
	movq	 8(%rsp), %r12
	shlq	 $3, %r12		/* r12 = 8*nj : B/tmp row stride */
	movq	16(%rsp), %r11
	shlq	 $3, %r11		/* r11 = 8*nk : A row stride     */
	movq	 0(%rsp), %r13		/* i counter                     */
	movq	48(%rsp), %r15		/* &tmp[i,0]                     */
	movq	56(%rsp), %r14		/* &A[i,0]                       */

.Lrow1:
	movq	 8(%rsp), %rbp		/* columns remaining             */
	xorl	 %ebx, %ebx		/* byte offset of column block   */

.L1_16chk:
	cmpq	$16, %rbp
	jb	.L1_4chk

	/* ---- 16-column block: 4 ymm accumulators ---- */
	movq	64(%rsp), %rax
	leaq	(%rax,%rbx), %rax	/* &B[k,j] for the block         */
	movq	%r14, %rcx		/* &A[i,k]                       */
	movq	16(%rsp), %rdx		/* k counter = nk                */
	vbroadcastsd	32(%rsp), %ymm6	/* alpha x 4                     */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
.Lk1_16:
	vbroadcastsd	(%rcx), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4		/* alpha * A[i,k]        */
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	32(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	96(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$8, %rcx
	addq	%r12, %rax
	decq	%rdx
	jnz	.Lk1_16
	vmovupd	%ymm0,   (%r15,%rbx)
	vmovupd	%ymm1, 32(%r15,%rbx)
	vmovupd	%ymm2, 64(%r15,%rbx)
	vmovupd	%ymm3, 96(%r15,%rbx)
	addq	$128, %rbx
	subq	$16, %rbp
	jmp	.L1_16chk

.L1_4chk:
	cmpq	$4, %rbp
	jb	.L1_1chk

	/* ---- 4-column block ---- */
	movq	64(%rsp), %rax
	leaq	(%rax,%rbx), %rax
	movq	%r14, %rcx
	movq	16(%rsp), %rdx
	vbroadcastsd	32(%rsp), %ymm6
	vxorpd	%ymm0, %ymm0, %ymm0
.Lk1_4:
	vbroadcastsd	(%rcx), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$8, %rcx
	addq	%r12, %rax
	decq	%rdx
	jnz	.Lk1_4
	vmovupd	%ymm0, (%r15,%rbx)
	addq	$32, %rbx
	subq	$4, %rbp
	jmp	.L1_4chk

.L1_1chk:
	testq	%rbp, %rbp
	jz	.Lrow1next

	/* ---- single column (scalar) ---- */
	movq	64(%rsp), %rax
	leaq	(%rax,%rbx), %rax
	movq	%r14, %rcx
	movq	16(%rsp), %rdx
	vmovsd	32(%rsp), %xmm6
	vxorpd	%xmm0, %xmm0, %xmm0
.Lk1_1:
	vmovsd	(%rcx), %xmm4
	vmulsd	%xmm6, %xmm4, %xmm4		/* alpha * A[i,k]      */
	vmulsd	(%rax), %xmm4, %xmm4		/* * B[k,j]            */
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rcx
	addq	%r12, %rax
	decq	%rdx
	jnz	.Lk1_1
	vmovsd	%xmm0, (%r15,%rbx)
	addq	$8, %rbx
	decq	%rbp
	jmp	.L1_1chk

.Lrow1next:
	addq	%r12, %r15		/* next tmp row */
	addq	%r11, %r14		/* next A row   */
	decq	%r13
	jnz	.Lrow1

	/* ==========================================================
	 * stage 2:  D = beta * D + tmp * C
	 *   same column blocking over the columns of D / C
	 * ========================================================== */
	movq	24(%rsp), %r12
	shlq	$3, %r12		/* r12 = 8*nl : C/D row stride   */
	movq	 8(%rsp), %r11
	shlq	$3, %r11		/* r11 = 8*nj : tmp row stride   */
	movq	 0(%rsp), %r13		/* i counter                     */
	movq	48(%rsp), %r14		/* &tmp[i,0]                     */
	movq	80(%rsp), %r15		/* &D[i,0]                       */

.Lrow2:
	movq	24(%rsp), %rbp
	xorl	%ebx, %ebx

.L2_16chk:
	cmpq	$16, %rbp
	jb	.L2_4chk

	/* ---- 16-column block ---- */
	movq	72(%rsp), %rax
	leaq	(%rax,%rbx), %rax	/* &C[k,l] for the block         */
	movq	%r14, %rcx		/* &tmp[i,k]                     */
	movq	 8(%rsp), %rdx		/* k counter = nj                */
	vbroadcastsd	40(%rsp), %ymm6	/* beta x 4                      */
	vmovupd	  (%r15,%rbx), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
	vmovupd	32(%r15,%rbx), %ymm1
	vmulpd	%ymm6, %ymm1, %ymm1
	vmovupd	64(%r15,%rbx), %ymm2
	vmulpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%r15,%rbx), %ymm3
	vmulpd	%ymm6, %ymm3, %ymm3
.Lk2_16:
	vbroadcastsd	(%rcx), %ymm4
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	32(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	96(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$8, %rcx
	addq	%r12, %rax
	decq	%rdx
	jnz	.Lk2_16
	vmovupd	%ymm0,   (%r15,%rbx)
	vmovupd	%ymm1, 32(%r15,%rbx)
	vmovupd	%ymm2, 64(%r15,%rbx)
	vmovupd	%ymm3, 96(%r15,%rbx)
	addq	$128, %rbx
	subq	$16, %rbp
	jmp	.L2_16chk

.L2_4chk:
	cmpq	$4, %rbp
	jb	.L2_1chk

	/* ---- 4-column block ---- */
	movq	72(%rsp), %rax
	leaq	(%rax,%rbx), %rax
	movq	%r14, %rcx
	movq	 8(%rsp), %rdx
	vbroadcastsd	40(%rsp), %ymm6
	vmovupd	(%r15,%rbx), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
.Lk2_4:
	vbroadcastsd	(%rcx), %ymm4
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$8, %rcx
	addq	%r12, %rax
	decq	%rdx
	jnz	.Lk2_4
	vmovupd	%ymm0, (%r15,%rbx)
	addq	$32, %rbx
	subq	$4, %rbp
	jmp	.L2_4chk

.L2_1chk:
	testq	%rbp, %rbp
	jz	.Lrow2next

	/* ---- single column (scalar) ---- */
	movq	72(%rsp), %rax
	leaq	(%rax,%rbx), %rax
	movq	%r14, %rcx
	movq	 8(%rsp), %rdx
	vmovsd	(%r15,%rbx), %xmm0
	vmulsd	40(%rsp), %xmm0, %xmm0		/* D * beta            */
.Lk2_1:
	vmovsd	(%rcx), %xmm4
	vmulsd	(%rax), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rcx
	addq	%r12, %rax
	decq	%rdx
	jnz	.Lk2_1
	vmovsd	%xmm0, (%r15,%rbx)
	addq	$8, %rbx
	decq	%rbp
	jmp	.L2_1chk

.Lrow2next:
	addq	%r12, %r15		/* next D row   */
	addq	%r11, %r14		/* next tmp row */
	decq	%r13
	jnz	.Lrow2

	/* ---------- epilogue ---------- */
	vzeroupper
	addq	$88, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
