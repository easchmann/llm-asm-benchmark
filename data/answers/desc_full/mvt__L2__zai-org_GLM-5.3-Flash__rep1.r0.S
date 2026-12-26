# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# x1 = x1 + A*y_1   (row-wise dot products)
# x2 = x2 + A^T*y_2 (column-wise accumulation over rows)
#
# System V AMD64 args:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

	.section .text
	.globl	mvt
	.type	mvt, @function
mvt:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbx		/* n                        */
	mov	%rsi, %r12		/* x1                       */
	mov	%rdx, %r13		/* x2                       */
	mov	%rcx, %r14		/* y_1                      */
	mov	%r8,  %r15		/* y_2                      */
	mov	%r9,  %rbp		/* A                        */

	/* ================= Part 1: x1[i] += sum_j A[i*n+j]*y_1[j] ==== */
	xor	%ecx, %ecx		/* i = 0                    */
.Lp1_row:
	mov	%rcx, %rax
	imul	%rbx, %rax		/* rax = i*n                */
	lea	(%rbp,%rax,8), %r10	/* r10 = &A[i*n]            */

	/* vector part: 4 doubles at a time */
	mov	%rbx, %r11
	shr	$2, %r11		/* number of 4-wide blocks  */
	mov	%r10, %rdx		/* a ptr                    */
	mov	%r14, %rsi		/* y_1 ptr                  */
	vxorpd	%ymm1, %ymm1, %ymm1	/* accumulator = 0          */
	test	%r11, %r11
	jz	.Lp1_scalar
.Lp1_vec:
	vmovupd	(%rdx), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$32, %rdx
	add	$32, %rsi
	dec	%r11
	jnz	.Lp1_vec
	/* horizontal sum of 4 lanes */
	vextractf128 $1, %ymm1, %xmm0
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* both lanes = total sum   */
	jmp	.Lp1_tail
.Lp1_scalar:
	vxorpd	%xmm0, %xmm0, %xmm0
.Lp1_tail:
	/* scalar remainder: n & 3 elements, starting at n & ~3 */
	mov	%rbx, %r11
	and	$3, %r11
	jz	.Lp1_store
	mov	%rbx, %rax
	and	$-4, %rax
	lea	(%r10,%rax,8), %rdx	/* &row[n & ~3]             */
	lea	(%r14,%rax,8), %rsi	/* &y_1[n & ~3]             */
.Lp1_srem:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rsi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rdx
	add	$8, %rsi
	dec	%r11
	jnz	.Lp1_srem
.Lp1_store:
	vaddsd	(%r12,%rcx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rcx,8)
	inc	%rcx
	cmp	%rbx, %rcx
	jl	.Lp1_row

	/* ============ Part 2: x2[j] += A[i*n+j]*y_2[i] for each i ==== */
	xor	%ecx, %ecx		/* i = 0                    */
.Lp2_row:
	vbroadcastsd (%r15,%rcx,8), %ymm3	/* ymm3 = y_2[i] in all lanes */
	mov	%rcx, %rax
	imul	%rbx, %rax
	lea	(%rbp,%rax,8), %r10	/* r10 = &A[i*n]            */

	mov	%rbx, %r11
	shr	$2, %r11
	mov	%r13, %rdx		/* x2 ptr                   */
	mov	%r10, %rsi		/* row ptr                  */
	test	%r11, %r11
	jz	.Lp2_scalar
.Lp2_vec:
	vmovupd	(%rdx), %ymm0
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	add	$32, %rdx
	add	$32, %rsi
	dec	%r11
	jnz	.Lp2_vec
.Lp2_scalar:
	mov	%rbx, %r11
	and	$3, %r11
	jz	.Lp2_next
	mov	%rbx, %rax
	and	$-4, %rax
	lea	(%r13,%rax,8), %rdx	/* &x2[n & ~3]              */
	lea	(%r10,%rax,8), %rsi	/* &row[n & ~3]             */
.Lp2_srem:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rsi), %xmm3, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	add	$8, %rdx
	add	$8, %rsi
	dec	%r11
	jnz	.Lp2_srem
.Lp2_next:
	inc	%rcx
	cmp	%rbx, %rcx
	jl	.Lp2_row

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
