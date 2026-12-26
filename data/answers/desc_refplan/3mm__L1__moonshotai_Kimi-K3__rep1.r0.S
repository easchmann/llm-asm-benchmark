/* mm3: E = A*B ; F = C*D ; G = E*F   (row-major, double)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * SysV: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *       stack on entry: [rsp+8]=A [+16]=B [+24]=F [+32]=C [+40]=D [+48]=G
 * After 6 pushes:       56=A 64=B 72=F 80=C 88=D 96=G
 *
 * Per product X(p x q) = Y(p x r) * Z(r x q):
 *   rbx=i, r13=row ptr of X, r14=row ptr of Y, rbp=k, r15=row ptr of Z,
 *   r12=base of Z, rax=j, r10=q&-4, ymm0=bcast Y[i][k], ymm1/ymm2 tmp.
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

/* ============ 1) E = A * B :  p=ni(rdi) r=nk(rdx) q=nj(rsi) ============ */
	movq	%r9, %r13		/* X = E */
	movq	56(%rsp), %r14		/* Y = A */
	movq	64(%rsp), %r12		/* Z = B */
	movq	%rsi, %r10
	andq	$-4, %r10		/* q & -4 */
	xorl	%ebx, %ebx		/* i = 0 */
.Lrows_a:
	vxorpd	%ymm3, %ymm3, %ymm3	/* zero row i of X */
	xorl	%eax, %eax
.Lzv_a:
	cmpq	%r10, %rax
	jae	.Lzs_a
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lzv_a
.Lzs_a:
	cmpq	%rsi, %rax
	jae	.Lzdone_a
	movsd	%xmm3, (%r13,%rax,8)
	incq	%rax
	jmp	.Lzs_a
.Lzdone_a:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r12, %r15		/* Z row ptr = Z */
.Lk_a:
	vbroadcastsd (%r14,%rbp,8), %ymm0	/* Y[i][k] */
	xorl	%eax, %eax		/* j = 0 */
.Ljv_a:
	cmpq	%r10, %rax
	jae	.Ljs_a
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Ljv_a
.Ljs_a:
	cmpq	%rsi, %rax
	jae	.Ljdone_a
	movsd	(%r15,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%r13,%rax,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Ljs_a
.Ljdone_a:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	/* next row of Z */
	cmpq	%rdx, %rbp		/* k < r */
	jb	.Lk_a
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next row of X */
	leaq	(%r14,%rdx,8), %r14	/* next row of Y */
	cmpq	%rdi, %rbx		/* i < p */
	jb	.Lrows_a

/* ============ 2) F = C * D :  p=nj(rsi) r=nm(r8) q=nl(rcx) ============ */
	movq	72(%rsp), %r13		/* X = F */
	movq	80(%rsp), %r14		/* Y = C */
	movq	88(%rsp), %r12		/* Z = D */
	movq	%rcx, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
.Lrows_b:
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax
.Lzv_b:
	cmpq	%r10, %rax
	jae	.Lzs_b
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lzv_b
.Lzs_b:
	cmpq	%rcx, %rax
	jae	.Lzdone_b
	movsd	%xmm3, (%r13,%rax,8)
	incq	%rax
	jmp	.Lzs_b
.Lzdone_b:
	xorl	%ebp, %ebp
	movq	%r12, %r15
.Lk_b:
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
.Ljv_b:
	cmpq	%r10, %rax
	jae	.Ljs_b
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Ljv_b
.Ljs_b:
	cmpq	%rcx, %rax
	jae	.Ljdone_b
	movsd	(%r15,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%r13,%rax,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Ljs_b
.Ljdone_b:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15
	cmpq	%r8, %rbp		/* k < r */
	jb	.Lk_b
	incq	%rbx
	leaq	(%r13,%rcx,8), %r13
	leaq	(%r14,%r8,8), %r14
	cmpq	%rsi, %rbx		/* i < p */
	jb	.Lrows_b

/* ============ 3) G = E * F :  p=ni(rdi) r=nj(rsi) q=nl(rcx) ============ */
	movq	96(%rsp), %r13		/* X = G */
	movq	%r9, %r14		/* Y = E */
	movq	72(%rsp), %r12		/* Z = F */
	movq	%rcx, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
.Lrows_c:
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax
.Lzv_c:
	cmpq	%r10, %rax
	jae	.Lzs_c
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lzv_c
.Lzs_c:
	cmpq	%rcx, %rax
	jae	.Lzdone_c
	movsd	%xmm3, (%r13,%rax,8)
	incq	%rax
	jmp	.Lzs_c
.Lzdone_c:
	xorl	%ebp, %ebp
	movq	%r12, %r15
.Lk_c:
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
.Ljv_c:
	cmpq	%r10, %rax
	jae	.Ljs_c
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Ljv_c
.Ljs_c:
	cmpq	%rcx, %rax
	jae	.Ljdone_c
	movsd	(%r15,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%r13,%rax,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Ljs_c
.Ljdone_c:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15
	cmpq	%rsi, %rbp		/* k < r */
	jb	.Lk_c
	incq	%rbx
	leaq	(%r13,%rcx,8), %r13
	leaq	(%r14,%rsi,8), %r14
	cmpq	%rdi, %rbx		/* i < p */
	jb	.Lrows_c

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
