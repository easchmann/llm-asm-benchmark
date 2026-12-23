	.text
	.globl	trmm
	.type	trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V AMD64:
 *   m     -> %rdi
 *   n     -> %rsi
 *   alpha -> %xmm0
 *   A     -> %rdx
 *   B     -> %rcx
 *
 * Register map after prologue:
 *   %r12 = m,  %r13 = n,  %r14 = A,  %r15 = B
 *   %rbx = i (outer row index)
 *   %rbp = (n & ~3) * 8          = byte length of full 4-wide part of a row
 *   %r10 = kcount = m-1-i        (inner-loop trip count, decremented per row)
 *   %rcx = k-loop counter
 *   %r8  = walking &A[k*m+i]     (steps by 8*m bytes)
 *   %r9  = walking &B[k*n+j0]    (steps by 8*n bytes)
 *   %rax = &B[i*n+j0]
 *   %r11 = byte offset of column j0 within the current row
 *   %rdi = &B[i*n]       (row-i base,        advances by 8*n per row)
 *   %rsi = &B[(i+1)*n]   (row-(i+1) base,    advances by 8*n per row)
 *   %rdx = &A[(i+1)*m+i] (column-i tail base, advances by 8*(m+1) per row)
 *   %ymm0 = alpha in all 4 lanes; %xmm0 = alpha in both lanes
 */
trmm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		/* m */
	mov	%rsi, %r13		/* n */
	mov	%rdx, %r14		/* A */
	mov	%rcx, %r15		/* B */

	/* broadcast alpha: ymm0 = {a,a,a,a}, xmm0 = {a,a}  (pure AVX) */
	vmovddup	%xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	/* rbp = byte size of the 4-column vector part of a B row */
	mov	%r13, %rbp
	and	$-4, %rbp		/* n & ~3 */
	shl	$3, %rbp		/* * 8 bytes */

	lea	-1(%r12), %r10		/* kcount = m-1 (for i = 0) */
	mov	%r15, %rdi		/* &B[0*n] */
	lea	(%r15,%r13,8), %rsi	/* &B[1*n] */
	lea	(%r14,%r12,8), %rdx	/* &A[1*m + 0] */
	xor	%ebx, %ebx		/* i = 0 */

.Lrow:
	/*---------------- 4-wide chunks over columns ----------------*/
	xor	%r11d, %r11d		/* j0 byte offset = 0 */
	test	%rbp, %rbp
	jz	.Ltail2check
.Lvec4:
	lea	(%rdi,%r11), %rax	/* &B[i*n + j0] */
	vmovupd	(%rax), %ymm1		/* acc = B[i][j0..j0+3] */
	mov	%rdx, %r8		/* &A[(i+1)*m + i] */
	lea	(%rsi,%r11), %r9	/* &B[(i+1)*n + j0] */
	mov	%r10, %rcx
	test	%rcx, %rcx
	jz	.Lscale4		/* zero-trip guard (i == m-1) */
.Lk4:
	vbroadcastsd	(%r8), %ymm2	/* A[k*m+i] */
	vmovupd	(%r9), %ymm3		/* B[k*n + j0..j0+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	lea	(%r8,%r12,8), %r8	/* k++: next row of A (8*m bytes) */
	lea	(%r9,%r13,8), %r9	/* next row of B (8*n bytes) */
	dec	%rcx
	jnz	.Lk4
.Lscale4:
	vmulpd	%ymm0, %ymm1, %ymm1	/* alpha * acc */
	vmovupd	%ymm1, (%rax)
	add	$32, %r11		/* next 4 columns */
	cmp	%rbp, %r11
	jb	.Lvec4

.Ltail2check:
	test	$2, %r13		/* one 2-wide chunk if n % 4 has bit 1 */
	jz	.Ltail1check
	lea	(%rdi,%r11), %rax
	vmovupd	(%rax), %xmm1		/* acc = B[i][j0..j0+1] */
	mov	%rdx, %r8
	lea	(%rsi,%r11), %r9
	mov	%r10, %rcx
	test	%rcx, %rcx
	jz	.Lscale2
.Lk2:
	vmovddup	(%r8), %xmm2	/* broadcast A[k*m+i] to 2 lanes */
	vmovupd	(%r9), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1
	lea	(%r8,%r12,8), %r8
	lea	(%r9,%r13,8), %r9
	dec	%rcx
	jnz	.Lk2
.Lscale2:
	vmulpd	%xmm0, %xmm1, %xmm1	/* alpha * acc (both lanes) */
	vmovupd	%xmm1, (%rax)
	add	$16, %r11		/* next 2 columns */

.Ltail1check:
	test	$1, %r13		/* one scalar element if n is odd */
	jz	.Lnextrow
	lea	(%rdi,%r11), %rax
	vmovsd	(%rax), %xmm1		/* acc = B[i][j0] */
	mov	%rdx, %r8
	lea	(%rsi,%r11), %r9
	mov	%r10, %rcx
	test	%rcx, %rcx
	jz	.Lscale1
.Lk1:
	vmovsd	(%r8), %xmm2		/* A[k*m+i] */
	vmovsd	(%r9), %xmm3		/* B[k*n + j0] */
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	lea	(%r8,%r12,8), %r8
	lea	(%r9,%r13,8), %r9
	dec	%rcx
	jnz	.Lk1
.Lscale1:
	vmulsd	%xmm0, %xmm1, %xmm1	/* alpha * acc */
	vmovsd	%xmm1, (%rax)

.Lnextrow:
	lea	(%rdi,%r13,8), %rdi	/* &B[i*n]     += 8*n */
	lea	(%rsi,%r13,8), %rsi	/* &B[(i+1)*n] += 8*n */
	lea	(%rdx,%r12,8), %rdx
	add	$8, %rdx		/* &A col base += 8*(m+1) */
	dec	%r10			/* kcount = m-1-i */
	inc	%rbx
	cmp	%r12, %rbx
	jb	.Lrow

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
