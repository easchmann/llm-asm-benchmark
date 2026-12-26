	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp

	/* Preserve the dimensions and E in callee-saved registers/locals. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8,  %rbx		/* nm */
	movq	%r9,  -48(%rbp)		/* E */

	/* Local slots:
	   -56(%rbp): Nvec = 4 * floor(N/4)
	   -64(%rbp): row_bytes = 8*N
	   -72(%rbp): left_row_bytes = 8*K
	   -80(%rbp): current stage number
	*/

	/* Stage 1: E = A * B, R=ni, K=nk, N=nj. */
	movq	$1, -80(%rbp)
	movq	%r12, %rdi
	movq	24(%rbp), %rsi		/* B */
	movq	%r13, %r8
	movq	%r14, %r9
	movq	-48(%rbp), %r10		/* E row */
	movq	16(%rbp), %r11		/* A row */

	movq	%r8, %rax
	andq	$-4, %rax
	movq	%rax, -56(%rbp)
	movq	%r8, %rax
	shlq	$3, %rax
	movq	%rax, -64(%rbp)
	movq	%r9, %rax
	shlq	$3, %rax
	movq	%rax, -72(%rbp)
	jmp	.Lmatmul

	/* Stage 2: F = C * D, R=nj, K=nm, N=nl. */
.Lsetup_stage2:
	movq	$2, -80(%rbp)
	movq	%r13, %rdi
	movq	48(%rbp), %rsi		/* D */
	movq	%r15, %r8
	movq	%rbx, %r9
	movq	32(%rbp), %r10		/* F row */
	movq	40(%rbp), %r11		/* C row */

	movq	%r8, %rax
	andq	$-4, %rax
	movq	%rax, -56(%rbp)
	movq	%r8, %rax
	shlq	$3, %rax
	movq	%rax, -64(%rbp)
	movq	%r9, %rax
	shlq	$3, %rax
	movq	%rax, -72(%rbp)
	jmp	.Lmatmul

	/* Stage 3: G = E * F, R=ni, K=nj, N=nl. */
.Lsetup_stage3:
	movq	$3, -80(%rbp)
	movq	%r12, %rdi
	movq	32(%rbp), %rsi		/* F */
	movq	%r15, %r8
	movq	%r13, %r9
	movq	56(%rbp), %r10		/* G row */
	movq	-48(%rbp), %r11		/* E row */

	movq	%r8, %rax
	andq	$-4, %rax
	movq	%rax, -56(%rbp)
	movq	%r8, %rax
	shlq	$3, %rax
	movq	%rax, -64(%rbp)
	movq	%r9, %rax
	shlq	$3, %rax
	movq	%rax, -72(%rbp)

	/* Generic stage:
	   RDI = output rows remaining
	   RSI = right-hand matrix base
	   R8  = N, output columns
	   R9  = K, reduction length
	   R10 = current output row
	   R11 = current left-hand row
	   RAX = current output column j
	   RCX = reduction index k
	   RDX = pointer into the right-hand matrix
	*/
.Lmatmul:
.Lrow_loop:
	xorl	%eax, %eax		/* j = 0 */

.Lvector_column_test:
	cmpq	-56(%rbp), %rax
	jae	.Lscalar_column_test

	vxorpd	%ymm2, %ymm2, %ymm2
	leaq	(%rsi,%rax,8), %rdx	/* &M[0][j] */
	xorl	%ecx, %ecx		/* k = 0 */

.Lvector_k_loop:
	vbroadcastsd	(%r11,%rcx,8), %ymm0
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	-64(%rbp), %rdx		/* advance to M[k+1][j] */
	incq	%rcx
	cmpq	%r9, %rcx
	jb	.Lvector_k_loop

	vmovupd	%ymm2, (%r10,%rax,8)
	addq	$4, %rax
	jmp	.Lvector_column_test

.Lscalar_column_test:
	cmpq	%r8, %rax
	jae	.Lrow_finished

	vxorpd	%xmm2, %xmm2, %xmm2
	leaq	(%rsi,%rax,8), %rdx	/* &M[0][j] */
	xorl	%ecx, %ecx		/* k = 0 */

.Lscalar_k_loop:
	vmovsd	(%r11,%rcx,8), %xmm0
	vmulsd	(%rdx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	-64(%rbp), %rdx		/* advance to M[k+1][j] */
	incq	%rcx
	cmpq	%r9, %rcx
	jb	.Lscalar_k_loop

	vmovsd	%xmm2, (%r10,%rax,8)
	incq	%rax
	jmp	.Lscalar_column_test

.Lrow_finished:
	addq	-64(%rbp), %r10		/* next output row */
	addq	-72(%rbp), %r11		/* next left-hand row */
	decq	%rdi
	jnz	.Lrow_loop

	cmpq	$1, -80(%rbp)
	je	.Lsetup_stage2
	cmpq	$2, -80(%rbp)
	je	.Lsetup_stage3

	vzeroupper
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
