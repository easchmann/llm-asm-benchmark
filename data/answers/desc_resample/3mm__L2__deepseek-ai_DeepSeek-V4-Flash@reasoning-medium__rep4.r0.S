/* mm3: G = (A*B)*(C*D) using E and F as scratch */
	.text
	.globl mm3
	.type mm3,@function

/*
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)
*/
mm3:
	push	%rbp
	mov	%rsp, %rbp
	/* save callee-saved */
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$56, %rsp		/* align and room for locals */

	/* store E at -8(%rbp) */
	mov	%r9, -8(%rbp)

	/* copy sizes */
	mov	%rdi, %rbx		/* ni */
	mov	%rsi, %r12		/* nj */
	mov	%rdx, %r13		/* nk */
	mov	%rcx, %r14		/* nl */
	mov	%r8, %r15		/* nm */

	/* ---- compute E = A*B ---- */
	mov	%rbx, %rdi		/* ni */
	mov	%r13, %rsi		/* nk */
	mov	%r12, %rdx		/* nj */
	mov	16(%rbp), %rcx		/* A */
	mov	24(%rbp), %r8		/* B */
	mov	-8(%rbp), %r9		/* E */
	call	.Lmatmul

	/* ---- compute F = C*D ---- */
	mov	%r12, %rdi		/* nj */
	mov	%r15, %rsi		/* nm */
	mov	%r14, %rdx		/* nl */
	mov	40(%rbp), %rcx		/* C */
	mov	48(%rbp), %r8		/* D */
	mov	32(%rbp), %r9		/* F */
	call	.Lmatmul

	/* ---- compute G = E*F ---- */
	mov	%rbx, %rdi		/* ni */
	mov	%r12, %rsi		/* nj */
	mov	%r14, %rdx		/* nl */
	mov	-8(%rbp), %rcx		/* E */
	mov	32(%rbp), %r8		/* F */
	mov	56(%rbp), %r9		/* G */
	call	.Lmatmul

	/* return */
	add	$56, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/*
   internal routine: C = A * B
   input:
     rdi = m (rows of A)
     rsi = k (inner)
     rdx = n (columns of B)
     rcx = A (m x k)
     r8  = B (k x n)
     r9  = C (m x n)
   clobbers: r10,r11,rax,rcx,rdx,xmm0,xmm1,xmm2
   callee-saved preserved (uses none of them)
*/
.Lmatmul:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp		/* align 16 */

	mov	%rdi, %rbx		/* m */
	mov	%rsi, %r12		/* k */
	mov	%rdx, %r13		/* n */
	mov	%rcx, %r14		/* A */
	mov	%r8, %r15		/* B */
	mov	%r9, (%rsp)		/* C */

	xor	%r10, %r10		/* i = 0 */
.Li_loop:
	cmp	%rbx, %r10
	jge	.Ldone_matmul

	xor	%r11, %r11		/* j = 0 */
.Lj_loop:
	cmp	%r13, %r11
	jge	.Lnext_i

	xorpd	%xmm0, %xmm0		/* sum = 0.0 */

	xor	%rcx, %rcx		/* inner index = 0 */
.Lk_loop:
	cmp	%r12, %rcx
	jge	.Lstore

	/* load A[i][idx] */
	mov	%r10, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	shl	$3, %rax
	add	%r14, %rax
	movsd	(%rax), %xmm1

	/* load B[idx][j] */
	mov	%rcx, %rax
	imul	%r13, %rax
	add	%r11, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	(%rax), %xmm2

	/* sum += A * B */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	inc	%rcx
	jmp	.Lk_loop

.Lstore:
	/* C[i][j] = sum */
	mov	(%rsp), %rax		/* C pointer */
	mov	%r10, %rdx
	imul	%r13, %rdx
	add	%r11, %rdx
	shl	$3, %rdx
	add	%rax, %rdx
	movsd	%xmm0, (%rdx)

	inc	%r11
	jmp	.Lj_loop

.Lnext_i:
	inc	%r10
	jmp	.Li_loop

.Ldone_matmul:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size mm3, .-mm3
