/*  mm3(long ni, long nj, long nk, long nl, long nm,
       double *E, const double *A, const double *B,
       double *F, const double *C, const double *D, double *G)

   Computes  G = (A*B)(C*D),  using E = A*B and F = C*D as intermediates.

   System V register map:
     rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
   After the six callee-saved pushes the stack arguments sit at
     A 56(%rsp), B 64(%rsp), F 72(%rsp), C 80(%rsp), D 88(%rsp), G 96(%rsp)

   Loop register map used for every product X = Y*Z (p x r)(r x q):
     rbx  = i           (row index)
     r13  = &X[i][0]    (row pointer, advances 8*q)
     r14  = &Y[i][0]    (advances 8 per k, i.e. 8*r per row)
     rbp  = k           (inner index)
     r15  = &Z[k][0]    (reset to Z for every i, advances 8*q per k)
     r12  = Z           (base pointer)
     rax  = j           (column index)
     r10  = q & ~3      (vectorised column count)
   ymm0 = broadcast of Y[i][k], ymm1/ymm2 = scratch.  All loads/stores unaligned.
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

	/* ----------------------------------------------------------------
	 * 1) E = A * B      rows: ni (rdi)   inner: nk (rdx)   cols: nj (rsi)
	 * ------------------------------------------------------------- */
	movq	56(%rsp), %r14		/* Y = A */
	movq	64(%rsp), %r12		/* Z = B */
	movq	%r9, %r13		/* X = E */
	movq	%rsi, %r10
	andq	$-4, %r10		/* q & ~3 */
	xorl	%ebx, %ebx		/* i = 0 */

.L1_row:
	xorl	%eax, %eax
	vpxor	%ymm1, %ymm1, %ymm1
.L1_zv:
	cmpq	%r10, %rax
	jae	.L1_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_zv
.L1_zs:
	cmpq	%rsi, %rax
	jae	.L1_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_zs
.L1_zd:
	movq	%r12, %r15		/* &Z[k][0] = &B[k][0] */
	xorl	%ebp, %ebp		/* k = 0 */
.L1_k:
	cmpq	%rdx, %rbp
	jae	.L1_nr
	vbroadcastsd (%r14), %ymm0	/* ymm0 = A[i][k] */
	addq	$8, %r14
	xorl	%eax, %eax
.L1_jv:
	cmpq	%r10, %rax
	jae	.L1_js
	vmovupd	(%r15,%rax,8), %ymm2
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_jv
.L1_js:
	cmpq	%rsi, %rax
	jae	.L1_nk
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_js
.L1_nk:
	leaq	(%r15,%rsi,8), %r15	/* next row of B */
	incq	%rbp
	jmp	.L1_k
.L1_nr:
	leaq	(%r13,%rsi,8), %r13	/* next row of E */
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.L1_row

	/* ----------------------------------------------------------------
	 * 2) F = C * D      rows: nj (rsi)   inner: nm (r8)   cols: nl (rcx)
	 * ------------------------------------------------------------- */
	movq	80(%rsp), %r14		/* Y = C */
	movq	88(%rsp), %r12		/* Z = D */
	movq	72(%rsp), %r13		/* X = F */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & ~3 */
	xorl	%ebx, %ebx		/* i = 0 */

.L2_row:
	xorl	%eax, %eax
	vpxor	%ymm1, %ymm1, %ymm1
.L2_zv:
	cmpq	%r10, %rax
	jae	.L2_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_zv
.L2_zs:
	cmpq	%rcx, %rax
	jae	.L2_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L2_zs
.L2_zd:
	movq	%r12, %r15		/* &Z[k][0] = &D[k][0] */
	xorl	%ebp, %ebp		/* k = 0 */
.L2_k:
	cmpq	%r8, %rbp
	jae	.L2_nr
	vbroadcastsd (%r14), %ymm0	/* ymm0 = C[i][k] */
	addq	$8, %r14
	xorl	%eax, %eax
.L2_jv:
	cmpq	%r10, %rax
	jae	.L2_js
	vmovupd	(%r15,%rax,8), %ymm2
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_jv
.L2_js:
	cmpq	%rcx, %rax
	jae	.L2_nk
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.L2_js
.L2_nk:
	leaq	(%r15,%rcx,8), %r15	/* next row of D */
	incq	%rbp
	jmp	.L2_k
.L2_nr:
	leaq	(%r13,%rcx,8), %r13	/* next row of F */
	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.L2_row

	/* ----------------------------------------------------------------
	 * 3) G = E * F      rows: ni (rdi)   inner: nj (rsi)   cols: nl (rcx)
	 * ------------------------------------------------------------- */
	movq	%r9, %r14		/* Y = E */
	movq	72(%rsp), %r12		/* Z = F */
	movq	96(%rsp), %r13		/* X = G */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & ~3 */
	xorl	%ebx, %ebx		/* i = 0 */

.L3_row:
	xorl	%eax, %eax
	vpxor	%ymm1, %ymm1, %ymm1
.L3_zv:
	cmpq	%r10, %rax
	jae	.L3_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_zv
.L3_zs:
	cmpq	%rcx, %rax
	jae	.L3_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L3_zs
.L3_zd:
	movq	%r12, %r15		/* &Z[k][0] = &F[k][0] */
	xorl	%ebp, %ebp		/* k = 0 */
.L3_k:
	cmpq	%rsi, %rbp
	jae	.L3_nr
	vbroadcastsd (%r14), %ymm0	/* ymm0 = E[i][k] */
	addq	$8, %r14
	xorl	%eax, %eax
.L3_jv:
	cmpq	%r10, %rax
	jae	.L3_js
	vmovupd	(%r15,%rax,8), %ymm2
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_jv
.L3_js:
	cmpq	%rcx, %rax
	jae	.L3_nk
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.L3_js
.L3_nk:
	leaq	(%r15,%rcx,8), %r15	/* next row of F */
	incq	%rbp
	jmp	.L3_k
.L3_nr:
	leaq	(%r13,%rcx,8), %r13	/* next row of G */
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.L3_row

	/* ---------------------------------------------------------------- */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
