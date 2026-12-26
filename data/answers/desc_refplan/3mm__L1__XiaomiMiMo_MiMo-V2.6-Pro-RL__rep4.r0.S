/* mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 * E = A * B     (ni x nk)*(nk x nj) -> ni x nj
 * F = C * D     (nj x nm)*(nm x nl) -> nj x nl
 * G = E * F     (ni x nj)*(nj x nl) -> ni x nl
 *
 * All matrices are row-major.  E, F may be used as scratch; G is written only.
 * System V AMD64 ABI, GNU assembler, AT&T syntax, AVX (256-bit) only.
 */

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* 6 pushes = 48 bytes: stack args moved from 8..48 to 56..96 (%rsp).
	 *   56(%rsp)=A  64(%rsp)=B  72(%rsp)=F
	 *   80(%rsp)=C  88(%rsp)=D  96(%rsp)=G
	 * Sizes stay in rdi(ni) rsi(nj) rdx(nk) rcx(nl) r8(nm) r9(E).
	 */

	xorl	%r11d, %r11d		/* zero, used for scalar tail stores */
	vxorps	%ymm2, %ymm2, %ymm2	/* zero vector, used for row zeroing */

	/* ============================================================
	 * 1) E = A * B : p = ni (rdi), r = nk (rdx), q = nj (rsi)
	 * ============================================================ */
	movq	%r9, %r13		/* r13 = row pointer of X (=E)     */
	movq	56(%rsp), %r14		/* r14 = row pointer of Y (=A)     */
	movq	64(%rsp), %r12		/* r12 = base of Z (=B)            */
	movq	%rsi, %r10
	andq	$-4, %r10		/* r10 = q & -4 (vector length)    */
	xorl	%ebx, %ebx		/* i = 0                           */
.L1_i:
	cmpq	%rdi, %rbx
	jge	.L1_iend
	movq	%r12, %r15		/* r15 = Z row start               */
	xorl	%ebp, %ebp		/* k = 0                           */
	xorl	%eax, %eax		/* j = 0                           */
.L1_zv:					/* zero row i of X: vector part    */
	cmpq	%r10, %rax
	jge	.L1_zs
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_zv
.L1_zs:					/* zero row i of X: scalar tail    */
	cmpq	%rsi, %rax
	jge	.L1_k
	movq	%r11, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_zs
.L1_k:					/* k loop                          */
	cmpq	%rdx, %rbp
	jge	.L1_kend
	vbroadcastsd (%r14,%rbp,8), %ymm0	/* y = Y[i][k]          */
	xorl	%eax, %eax
.L1_kv:					/* X[i][j] += y * Z[k][j], vector  */
	cmpq	%r10, %rax
	jge	.L1_ks
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_kv
.L1_ks:					/* scalar tail                     */
	cmpq	%rsi, %rax
	jge	.L1_kstep
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_ks
.L1_kstep:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	/* next row of Z: advance by 8*q */
	jmp	.L1_k
.L1_kend:
	leaq	(%r13,%rsi,8), %r13	/* next row of X: advance by 8*q */
	leaq	(%r14,%rdx,8), %r14	/* next row of Y: advance by 8*r */
	incq	%rbx
	jmp	.L1_i
.L1_iend:

	/* ============================================================
	 * 2) F = C * D : p = nj (rsi), r = nm (r8), q = nl (rcx)
	 * ============================================================ */
	movq	72(%rsp), %r13		/* r13 = row pointer of X (=F)     */
	movq	80(%rsp), %r14		/* r14 = row pointer of Y (=C)     */
	movq	88(%rsp), %r12		/* r12 = base of Z (=D)            */
	movq	%rcx, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
.L2_i:
	cmpq	%rsi, %rbx
	jge	.L2_iend
	movq	%r12, %r15
	xorl	%ebp, %ebp
	xorl	%eax, %eax
.L2_zv:
	cmpq	%r10, %rax
	jge	.L2_zs
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_zv
.L2_zs:
	cmpq	%rcx, %rax
	jge	.L2_k
	movq	%r11, (%r13,%rax,8)
	incq	%rax
	jmp	.L2_zs
.L2_k:
	cmpq	%r8, %rbp
	jge	.L2_kend
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
.L2_kv:
	cmpq	%r10, %rax
	jge	.L2_ks
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_kv
.L2_ks:
	cmpq	%rcx, %rax
	jge	.L2_kstep
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.L2_ks
.L2_kstep:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of Z: advance by 8*q */
	jmp	.L2_k
.L2_kend:
	leaq	(%r13,%rcx,8), %r13	/* next row of X: advance by 8*q */
	leaq	(%r14,%r8,8), %r14	/* next row of Y: advance by 8*r */
	incq	%rbx
	jmp	.L2_i
.L2_iend:

	/* ============================================================
	 * 3) G = E * F : p = ni (rdi), r = nj (rsi), q = nl (rcx)
	 * ============================================================ */
	movq	96(%rsp), %r13		/* r13 = row pointer of X (=G)     */
	movq	%r9, %r14		/* r14 = row pointer of Y (=E)     */
	movq	72(%rsp), %r12		/* r12 = base of Z (=F)            */
	movq	%rcx, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
.L3_i:
	cmpq	%rdi, %rbx
	jge	.L3_iend
	movq	%r12, %r15
	xorl	%ebp, %ebp
	xorl	%eax, %eax
.L3_zv:
	cmpq	%r10, %rax
	jge	.L3_zs
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_zv
.L3_zs:
	cmpq	%rcx, %rax
	jge	.L3_k
	movq	%r11, (%r13,%rax,8)
	incq	%rax
	jmp	.L3_zs
.L3_k:
	cmpq	%rsi, %rbp
	jge	.L3_kend
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
.L3_kv:
	cmpq	%r10, %rax
	jge	.L3_ks
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_kv
.L3_ks:
	cmpq	%rcx, %rax
	jge	.L3_kstep
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.L3_ks
.L3_kstep:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of Z: advance by 8*q */
	jmp	.L3_k
.L3_kend:
	leaq	(%r13,%rcx,8), %r13	/* next row of X: advance by 8*q */
	leaq	(%r14,%rsi,8), %r14	/* next row of Y: advance by 8*r */
	incq	%rbx
	jmp	.L3_i
.L3_iend:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
