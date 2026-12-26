/* call-id: 698578 */
/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)

   x1 = x1 + A*y_1
   x2 = x2 + A^T*y_2

   Single pass over A, row by row:
     for i:
        acc = 0
        b   = y_2[i]
        for j:
            a       = A[i*n+j]
            acc    += a * y_1[j]
            x2[j]  += a * b
        x1[i] += acc

   Registers:
     rdi = n
     rsi = x1
     rdx = x2
     rcx = y_1
     r8  = y_2
     r9  = pointer to current row of A
     rax = n*8  (row stride in bytes)
     r10 = i
     r11 = j
     rbx = loop bound scratch
*/

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	testq	%rdi, %rdi
	jle	.Ldone

	pushq	%rbx

	movq	%rdi, %rax
	shlq	$3, %rax		/* row stride in bytes */
	xorl	%r10d, %r10d		/* i = 0 */

.Lrow:
	vbroadcastsd	(%r8,%r10,8), %ymm1	/* b = y_2[i] (broadcast) */
	vxorpd	%ymm0, %ymm0, %ymm0		/* acc0 = 0 */
	vxorpd	%ymm7, %ymm7, %ymm7		/* acc1 = 0 */
	xorl	%r11d, %r11d			/* j = 0 */

	movq	%rdi, %rbx
	andq	$-8, %rbx			/* n & ~7 */
	testq	%rbx, %rbx
	jz	.Lafter8

	.p2align 4
.Lloop8:
	vmovupd	(%r9,%r11,8), %ymm2		/* a[j..j+3]   */
	vmovupd	32(%r9,%r11,8), %ymm3		/* a[j+4..j+7] */

	vmulpd	(%rcx,%r11,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	32(%rcx,%r11,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%rdx,%r11,8), %ymm2, %ymm2
	vaddpd	32(%rdx,%r11,8), %ymm3, %ymm3
	vmovupd	%ymm2, (%rdx,%r11,8)
	vmovupd	%ymm3, 32(%rdx,%r11,8)

	addq	$8, %r11
	cmpq	%rbx, %r11
	jb	.Lloop8

.Lafter8:
	vaddpd	%ymm7, %ymm0, %ymm0

	movq	%rdi, %rbx
	andq	$-4, %rbx			/* n & ~3 */
	cmpq	%rbx, %r11
	jae	.Lafter4

	.p2align 4
.Lloop4:
	vmovupd	(%r9,%r11,8), %ymm2
	vmulpd	(%rcx,%r11,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%r11,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%r11,8)
	addq	$4, %r11
	cmpq	%rbx, %r11
	jb	.Lloop4

.Lafter4:
	/* horizontal sum of ymm0 into xmm0 (scalar) */
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	cmpq	%rdi, %r11
	jae	.Lstore

	.p2align 4
.Lloop1:
	vmovsd	(%r9,%r11,8), %xmm2
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm2, %xmm2		/* low 64 bits of xmm1 = y_2[i] */
	vaddsd	(%rdx,%r11,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r11,8)
	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lloop1

.Lstore:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	addq	%rax, %r9			/* next row of A */
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow

	vzeroupper
	popq	%rbx
.Ldone:
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
