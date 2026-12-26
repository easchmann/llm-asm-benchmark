/* call-id: 758958
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B
 *
 * A is m x m, unit lower triangular (diagonal implicit 1, only entries
 * A[k][i] with k > i are read).  B is m x n.  Both row-major.
 *
 * With C = A^T * B:
 *     C[i][j] = B[i][j] + sum_{k>i} A[k][i] * B[k][j]
 *
 * Rows of B are produced in increasing i, so when row i is written all
 * rows k > i still hold their original values -> in-place is safe.
 *
 * Loop order: panel of columns (outer) -> i -> k, so that the working
 * set for the repeated k-scans is a narrow column panel of B.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi		/* m <= 0 ? */
	jle	.Ldone
	test	%rsi, %rsi		/* n <= 0 ? */
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm15	/* alpha in all lanes */

	mov	%rsi, %r10
	shl	$3, %r10		/* r10 = n*8   (row stride of B)    */
	mov	%rcx, %r9		/* r9  = B base                     */
	lea	8(,%rdi,8), %r15	/* r15 = (m+1)*8 (step of &A[i+1][i])*/
	mov	%rsi, %r14		/* r14 = columns remaining          */
	mov	%rdi, %rsi
	shl	$4, %rsi		/* rsi = m*16 (two A rows)          */
	xor	%rbx, %rbx		/* rbx = column byte offset         */

/* ------------------------------------------------------------------ */
/* 8 columns at a time                                                */
/* ------------------------------------------------------------------ */
.Lpanel8:
	cmp	$8, %r14
	jl	.Lpanel4

	lea	(%r9,%rbx), %r13	/* &B[0][j]        */
	lea	(%rdx,%rdi,8), %r12	/* &A[1][0]        */
	mov	%rdi, %r11
	dec	%r11			/* kcount = m-1-i  */
.Li8:
	vmovupd	(%r13), %ymm0
	vmovupd	32(%r13), %ymm1
	test	%r11, %r11
	jle	.Ls8

	mov	%r12, %rax		/* &A[i+1][i] */
	lea	(%r13,%r10), %rbp	/* &B[i+1][j] */
	mov	%r11, %rcx
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6

	test	$1, %cl
	jz	.Lk8pair
	/* odd leftover iteration */
	vbroadcastsd (%rax), %ymm2
	vmulpd	(%rbp), %ymm2, %ymm3
	vmulpd	32(%rbp), %ymm2, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	lea	(%rax,%rdi,8), %rax
	add	%r10, %rbp
	dec	%rcx
	jz	.Lk8done

.Lk8pair:
	vbroadcastsd (%rax), %ymm2
	vbroadcastsd (%rax,%rdi,8), %ymm7
	vmulpd	(%rbp), %ymm2, %ymm3
	vmulpd	32(%rbp), %ymm2, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	add	%r10, %rbp
	vmulpd	(%rbp), %ymm7, %ymm3
	vmulpd	32(%rbp), %ymm7, %ymm4
	vaddpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm6, %ymm6
	add	%r10, %rbp
	add	%rsi, %rax
	sub	$2, %rcx
	jnz	.Lk8pair

.Lk8done:
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
.Ls8:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%r13)
	vmovupd	%ymm1, 32(%r13)

	add	%r10, %r13		/* next row of B          */
	add	%r15, %r12		/* &A[i+2][i+1]           */
	dec	%r11
	jns	.Li8

	add	$64, %rbx
	sub	$8, %r14
	jmp	.Lpanel8

/* ------------------------------------------------------------------ */
/* 4 columns                                                          */
/* ------------------------------------------------------------------ */
.Lpanel4:
	cmp	$4, %r14
	jl	.Lpanel1

	lea	(%r9,%rbx), %r13
	lea	(%rdx,%rdi,8), %r12
	mov	%rdi, %r11
	dec	%r11
.Li4:
	vmovupd	(%r13), %ymm0
	test	%r11, %r11
	jle	.Ls4

	mov	%r12, %rax
	lea	(%r13,%r10), %rbp
	mov	%r11, %rcx
	vxorpd	%ymm5, %ymm5, %ymm5

	test	$1, %cl
	jz	.Lk4pair
	vbroadcastsd (%rax), %ymm2
	vmulpd	(%rbp), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	lea	(%rax,%rdi,8), %rax
	add	%r10, %rbp
	dec	%rcx
	jz	.Lk4done

.Lk4pair:
	vbroadcastsd (%rax), %ymm2
	vbroadcastsd (%rax,%rdi,8), %ymm7
	vmulpd	(%rbp), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	add	%r10, %rbp
	vmulpd	(%rbp), %ymm7, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	add	%r10, %rbp
	add	%rsi, %rax
	sub	$2, %rcx
	jnz	.Lk4pair

.Lk4done:
	vaddpd	%ymm5, %ymm0, %ymm0
.Ls4:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13)

	add	%r10, %r13
	add	%r15, %r12
	dec	%r11
	jns	.Li4

	add	$32, %rbx
	sub	$4, %r14

/* ------------------------------------------------------------------ */
/* remaining single columns                                           */
/* ------------------------------------------------------------------ */
.Lpanel1:
	test	%r14, %r14
	jle	.Ldone
.Lp1:
	lea	(%r9,%rbx), %r13
	lea	(%rdx,%rdi,8), %r12
	mov	%rdi, %r11
	dec	%r11
.Li1:
	vmovsd	(%r13), %xmm0
	test	%r11, %r11
	jle	.Ls1

	mov	%r12, %rax
	lea	(%r13,%r10), %rbp
	mov	%r11, %rcx
	vxorpd	%xmm5, %xmm5, %xmm5

	test	$1, %cl
	jz	.Lk1pair
	vmovsd	(%rax), %xmm2
	vmulsd	(%rbp), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	lea	(%rax,%rdi,8), %rax
	add	%r10, %rbp
	dec	%rcx
	jz	.Lk1done

.Lk1pair:
	vmovsd	(%rax), %xmm2
	vmovsd	(%rax,%rdi,8), %xmm7
	vmulsd	(%rbp), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	add	%r10, %rbp
	vmulsd	(%rbp), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	add	%r10, %rbp
	add	%rsi, %rax
	sub	$2, %rcx
	jnz	.Lk1pair

.Lk1done:
	vaddsd	%xmm5, %xmm0, %xmm0
.Ls1:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)

	add	%r10, %r13
	add	%r15, %r12
	dec	%r11
	jns	.Li1

	add	$8, %rbx
	dec	%r14
	jnz	.Lp1

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
