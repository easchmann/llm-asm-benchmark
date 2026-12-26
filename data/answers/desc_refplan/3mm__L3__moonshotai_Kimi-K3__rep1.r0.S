	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* stack args now: A=56(%rsp), B=64, F=72, C=80, D=88, G=96 */

	vxorpd	%ymm3, %ymm3, %ymm3	/* zero register for clearing rows */

	/* ============ E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj) ============ */
	movq	56(%rsp), %r14		/* Y row pointer = A */
	movq	64(%rsp), %r12		/* Z base = B */
	movq	%r9, %r13		/* X row pointer = E */
	movq	%rsi, %r10
	andq	$-4, %r10		/* q & -4, q = nj */
	xorl	%ebx, %ebx		/* i = 0 */
.L1_i:
	cmpq	%rdi, %rbx		/* i >= ni ? */
	jae	.L1_done
	xorl	%eax, %eax		/* j = 0 : zero row i of E */
.L1_zv:
	cmpq	%r10, %rax
	jae	.L1_zs
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_zv
.L1_zs:
	cmpq	%rsi, %rax
	jae	.L1_kinit
	movq	$0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L1_zs
.L1_kinit:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r12, %r15		/* Z row pointer = B */
.L1_k:
	cmpq	%rdx, %rbp		/* k >= nk ? */
	jae	.L1_inext
	vbroadcastsd (%r14,%rbp,8), %ymm0	/* A[i][k] */
	xorl	%eax, %eax		/* j = 0 */
.L1_v:
	cmpq	%r10, %rax
	jae	.L1_s
	vmovupd	(%r15,%rax,8), %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_v
.L1_s:
	cmpq	%rsi, %rax
	jae	.L1_knext
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L1_s
.L1_knext:
	addq	$1, %rbp
	leaq	(%r15,%rsi,8), %r15	/* next row of B */
	jmp	.L1_k
.L1_inext:
	addq	$1, %rbx
	leaq	(%r13,%rsi,8), %r13	/* next row of E */
	leaq	(%r14,%rdx,8), %r14	/* next row of A */
	jmp	.L1_i
.L1_done:

	/* ============ F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl) ============ */
	movq	80(%rsp), %r14		/* Y row pointer = C */
	movq	88(%rsp), %r12		/* Z base = D */
	movq	72(%rsp), %r13		/* X row pointer = F */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & -4, q = nl */
	xorl	%ebx, %ebx		/* i = 0 */
.L2_i:
	cmpq	%rsi, %rbx		/* i >= nj ? */
	jae	.L2_done
	xorl	%eax, %eax		/* j = 0 : zero row i of F */
.L2_zv:
	cmpq	%r10, %rax
	jae	.L2_zs
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_zv
.L2_zs:
	cmpq	%rcx, %rax
	jae	.L2_kinit
	movq	$0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L2_zs
.L2_kinit:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r12, %r15		/* Z row pointer = D */
.L2_k:
	cmpq	%r8, %rbp		/* k >= nm ? */
	jae	.L2_inext
	vbroadcastsd (%r14,%rbp,8), %ymm0	/* C[i][k] */
	xorl	%eax, %eax		/* j = 0 */
.L2_v:
	cmpq	%r10, %rax
	jae	.L2_s
	vmovupd	(%r15,%rax,8), %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_v
.L2_s:
	cmpq	%rcx, %rax
	jae	.L2_knext
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L2_s
.L2_knext:
	addq	$1, %rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of D */
	jmp	.L2_k
.L2_inext:
	addq	$1, %rbx
	leaq	(%r13,%rcx,8), %r13	/* next row of F */
	leaq	(%r14,%r8,8), %r14	/* next row of C */
	jmp	.L2_i
.L2_done:

	/* ============ G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl) ============ */
	movq	%r9, %r14		/* Y row pointer = E */
	movq	72(%rsp), %r12		/* Z base = F */
	movq	96(%rsp), %r13		/* X row pointer = G */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & -4, q = nl */
	xorl	%ebx, %ebx		/* i = 0 */
.L3_i:
	cmpq	%rdi, %rbx		/* i >= ni ? */
	jae	.L3_done
	xorl	%eax, %eax		/* j = 0 : zero row i of G */
.L3_zv:
	cmpq	%r10, %rax
	jae	.L3_zs
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_zv
.L3_zs:
	cmpq	%rcx, %rax
	jae	.L3_kinit
	movq	$0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L3_zs
.L3_kinit:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r12, %r15		/* Z row pointer = F */
.L3_k:
	cmpq	%rsi, %rbp		/* k >= nj ? */
	jae	.L3_inext
	vbroadcastsd (%r14,%rbp,8), %ymm0	/* E[i][k] */
	xorl	%eax, %eax		/* j = 0 */
.L3_v:
	cmpq	%r10, %rax
	jae	.L3_s
	vmovupd	(%r15,%rax,8), %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_v
.L3_s:
	cmpq	%rcx, %rax
	jae	.L3_knext
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L3_s
.L3_knext:
	addq	$1, %rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of F */
	jmp	.L3_k
.L3_inext:
	addq	$1, %rbx
	leaq	(%r13,%rcx,8), %r13	/* next row of G */
	leaq	(%r14,%rsi,8), %r14	/* next row of E */
	jmp	.L3_i
.L3_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
