	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		/* tsteps */
	movq	%rsi, %r14		/* n */
	movq	%rdx, %r12		/* A */
	movq	%rcx, %r13		/* B */

	/* r10 = 8*n (j_stride in bytes) */
	movq	%r14, %rax
	shlq	$3, %rax
	movq	%rax, %r10

	/* r9 = 8*n*n (i_stride in bytes) */
	movq	%r14, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	movq	%rax, %r9

	/* r8 = n - 2 (max interior index) */
	leaq	-2(%r14), %r8

	/* Build 0.125 into ymm15 */
	movq	$0x3FC0000000000000, %rax
	movq	%rax, %xmm0
	vshufpd	$0x44, %xmm0, %xmm0, %xmm0	/* xmm0 has 4 copies of 0.125 */
	vinsertf128 $1, %xmm0, %ymm15, %ymm15	/* ymm15 has 8 copies of 0.125 */

	testq	%r15, %r15
	jz	.Lend

.Ltime_loop:
	/* ---- Substep 1: read A (r12), write B (r13) ---- */

	/* i_offset for i=1: (n*n + n + 1) * 8 */
	movq	%r9, %r11
	addq	%r10, %r11
	addq	$8,	%r11

	movl	$1, %edi
.Li_loop:
	leaq	(%r12, %r11), %rdx	/* pA for j=1, k=1 */
	leaq	(%r13, %r11), %rcx	/* pB for j=1, k=1 */
	movl	$1, %esi
.Lj_loop:
	movq	%rdx, %rbx		/* pA_k */
	movq	%rcx, %rbp		/* pB_k */
	movl	$1, %eax		/* k_start = 1 */

	/* k_loop: process interior k from 1 to n-2 */
.Lk_loop1:
	/* Check if we can process 8 elements: rax+7 <= r8 */
	movq	%rax, %rcx
	addq	$7, %rcx
	cmpq	%r8, %rcx
	jg	.Lk_scalar1

	/* Vector path: process 8 elements */
.Lk_vector1:
	vmovupd	(%rbx),		%ymm0		/* center: A[i][j][k..k+7] */
	leaq	(%rbx,%r9),	%rcx		/* i+1 */
	vmovupd	(%rcx),		%ymm1
	leaq	(%rbx,%r9,-1), %rcx		/* i-1 */
	vmovupd	(%rcx),		%ymm2
	leaq	(%rbx,%r10),	%rcx		/* j+1 */
	vmovupd	(%rcx),		%ymm3
	leaq	(%rbx,%r10,-1), %rcx		/* j-1 */
	vmovupd	(%rcx),		%ymm4
	vmovupd	8(%rbx),	%ymm5		/* k+1 */
	vmovupd	-8(%rbx),	%ymm6		/* k-1 */

	/* D_i A = (i_plus + i_minus) - 2*center */
	vaddpd	%ymm2, %ymm1, %ymm7
	vsubpd	%ymm0, %ymm7, %ymm7
	vsubpd	%ymm0, %ymm7, %ymm7

	/* D_j A */
	vaddpd	%ymm4, %ymm3, %ymm8
	vsubpd	%ymm0, %ymm8, %ymm8
	vsubpd	%ymm0, %ymm8, %ymm8

	/* D_k A */
	vaddpd	%ymm6, %ymm5, %ymm9
	vsubpd	%ymm0, %ymm9, %ymm9
	vsubpd	%ymm0, %ymm9, %ymm9

	/* sum = D_i + D_j + D_k */
	vaddpd	%ymm8, %ymm7, %ymm10
	vaddpd	%ymm9, %ymm10, %ymm10

	/* result = center + 0.125 * sum */
	vmulpd	%ymm15, %ymm10, %ymm10
	vaddpd	%ymm0, %ymm10, %ymm10

	vmovupd	%ymm10, (%rbp)

	addq	$64, %rbx		/* next chunk in k */
	addq	$64, %rbp
	addl	$8, %eax

	/* Check if more full chunks */
	movq	%rax, %rcx
	addq	$7, %rcx
	cmpq	%r8, %rcx
	jle	.Lk_vector1

	/* Fall through to scalar for remainder */
.Lk_scalar1:
.Lscalar_inner1:
	cmpq	%r8, %rax
	jg	.Lk_cont1

	movsd	(%rbx),		%xmm0		/* center */
	leaq	(%rbx,%r9),	%rcx
	movsd	(%rcx),		%xmm1		/* i+1 */
	leaq	(%rbx,%r9,-1), %rcx
	movsd	(%rcx),		%xmm2		/* i-1 */
	leaq	(%rbx,%r10),	%rcx
	movsd	(%rcx),		%xmm3		/* j+1 */
	leaq	(%rbx,%r10,-1), %rcx
	movsd	(%rcx),		%xmm4		/* j-1 */
	movsd	8(%rbx),	%xmm5		/* k+1 */
	movsd	-8(%rbx),	%xmm6		/* k-1 */

	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	subsd	%xmm0, %xmm1

	addsd	%xmm4, %xmm3
	subsd	%xmm0, %xmm3
	subsd	%xmm0, %xmm3

	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5
	subsd	%xmm0, %xmm5

	addsd	%xmm3, %xmm1
	addsd	%xmm5, %xmm1

	movsd	%ymm15, %xmm8
	mulsd	%xmm8, %xmm1

	movsd	%xmm0, %xmm7
	addsd	%xmm1, %xmm7
	movsd	%xmm7, (%rbp)

	addq	$8, %rbx
	addq	$8, %rbp
	addl	$1, %eax
	jmp	.Lscalar_inner1

.Lk_cont1:
	/* End of k-loop for this (i,j) */
	addl	$1, %esi
	addq	%r10, %rdx
	addq	%r10, %rcx
	cmpq	%r8, %rsi
	jle	.Lj_loop

	addl	$1, %edi
	addq	%r9, %r11
	cmpq	%r8, %rdi
	jle	.Li_loop

	/* ---- Substep 2: read B (r13), write A (r12) ---- */

	movq	%r9, %r11
	addq	%r10, %r11
	addq	$8,	%r11

	movl	$1, %edi
.Li_loop2:
	leaq	(%r13, %r11), %rdx	/* pA for j=1, k=1 (reading from B) */
	leaq	(%r12, %r11), %rcx	/* pB for j=1, k=1 (writing to A) */
	movl	$1, %esi
.Lj_loop2:
	movq	%rdx, %rbx		/* pA_k */
	movq	%rcx, %rbp		/* pB_k */
	movl	$1, %eax		/* k_start = 1 */

.Lk_loop2:
	movq	%rax, %rcx
	addq	$7, %rcx
	cmpq	%r8, %rcx
	jg	.Lk_scalar2

.Lk_vector2:
	vmovupd	(%rbx),		%ymm0
	leaq	(%rbx,%r9),	%rcx
	vmovupd	(%rcx),		%ymm1
	leaq	(%rbx,%r9,-1), %rcx
	vmovupd	(%rcx),		%ymm2
	leaq	(%rbx,%r10),	%rcx
	vmovupd	(%rcx),		%ymm3
	leaq	(%rbx,%r10,-1), %rcx
	vmovupd	(%rcx),		%ymm4
	vmovupd	8(%rbx),	%ymm5
	vmovupd	-8(%rbx),	%ymm6

	vaddpd	%ymm2, %ymm1, %ymm7
	vsubpd	%ymm0, %ymm7, %ymm7
	vsubpd	%ymm0, %ymm7, %ymm7

	vaddpd	%ymm4, %ymm3, %ymm8
	vsubpd	%ymm0, %ymm8, %ymm8
	vsubpd	%ymm0, %ymm8, %ymm8

	vaddpd	%ymm6, %ymm5, %ymm9
	vsubpd	%ymm0, %ymm9, %ymm9
	vsubpd	%ymm0, %ymm9, %ymm9

	vaddpd	%ymm8, %ymm7, %ymm10
	vaddpd	%ymm9, %ymm10, %ymm10

	vmulpd	%ymm15, %ymm10, %ymm10
	vaddpd	%ymm0, %ymm10, %ymm10

	vmovupd	%ymm10, (%rbp)

	addq	$64, %rbx
	addq	$64, %rbp
	addl	$8, %eax

	movq	%rax, %rcx
	addq	$7, %rcx
	cmpq	%r8, %rcx
	jle	.Lk_vector2

.Lk_scalar2:
.Lscalar_inner2:
	cmpq	%r8, %rax
	jg	.Lk_cont2

	movsd	(%rbx),		%xmm0
	leaq	(%rbx,%r9),	%rcx
	movsd	(%rcx),		%xmm1
	leaq	(%rbx,%r9,-1), %rcx
	movsd	(%rcx),		%xmm2
	leaq	(%rbx,%r10),	%rcx
	movsd	(%rcx),		%xmm3
	leaq	(%rbx,%r10,-1), %rcx
	movsd	(%rcx),		%xmm4
	movsd	8(%rbx),	%xmm5
	movsd	-8(%rbx),	%xmm6

	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	subsd	%xmm0, %xmm1

	addsd	%xmm4, %xmm3
	subsd	%xmm0, %xmm3
	subsd	%xmm0, %xmm3

	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5
	subsd	%xmm0, %xmm5

	addsd	%xmm3, %xmm1
	addsd	%xmm5, %xmm1

	movsd	%ymm15, %xmm8
	mulsd	%xmm8, %xmm1

	movsd	%xmm0, %xmm7
	addsd	%xmm1, %xmm7
	movsd	%xmm7, (%rbp)

	addq	$8, %rbx
	addq	$8, %rbp
	addl	$1, %eax
	jmp	.Lscalar_inner2

.Lk_cont2:
	addl	$1, %esi
	addq	%r10, %rdx
	addq	%r10, %rcx
	cmpq	%r8, %rsi
	jle	.Lj_loop2

	addl	$1, %edi
	addq	%r9, %r11
	cmpq	%r8, %rdi
	jle	.Li_loop2

	decq	%r15
	jnz	.Ltime_loop

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size heat3d, .-heat3d
