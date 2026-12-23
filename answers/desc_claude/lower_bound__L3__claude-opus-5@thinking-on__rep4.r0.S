	.text
	.globl	lower_bound
	.type	lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx            */

lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdx, %rdx		/* q <= 0 : nothing to do        */
	jle	.Ldone
	xorq	%r10, %r10		/* i = 0                         */
	testq	%rdi, %rdi		/* n <= 0 : every answer is 0    */
	jle	.Lzero

	leaq	-8(%rsi), %r11		/* sorted - 1 element           */
	movq	%rdx, %r9
	andq	$-4, %r9		/* q & ~3  = vector trip count  */
	jz	.Ltail

/* ---------------- 4 keys per iteration (AVX2) ------------------- */
.Lvec:
	vmovdqu	(%rcx,%r10,8), %ymm0	/* 4 keys                       */
	vpxor	%xmm1, %xmm1, %xmm1	/* base[0..3] = 0               */
	movq	%rdi, %rax		/* len = n                      */
	cmpq	$1, %rax
	jbe	.Lvfin

	.align	16
.Lvin:
	movq	%rax, %rbx
	shrq	$1, %rbx		/* half = len >> 1              */
	vmovq	%rbx, %xmm2
	vpbroadcastq %xmm2, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm3	/* probe = base + half          */
	vpcmpeqd %ymm4, %ymm4, %ymm4	/* gather mask = all ones       */
	vpgatherqq %ymm4, (%r11,%ymm3,8), %ymm5	/* sorted[base+half-1] */
	subq	%rbx, %rax		/* len -= half                  */
	vpcmpgtq %ymm5, %ymm0, %ymm6	/* key > value  <=>  value<key  */
	vpblendvb %ymm6, %ymm3, %ymm1, %ymm1	/* base += half (masked) */
	cmpq	$1, %rax
	ja	.Lvin

.Lvfin:
	vpcmpeqd %ymm4, %ymm4, %ymm4
	vpgatherqq %ymm4, (%rsi,%ymm1,8), %ymm5	/* sorted[base]        */
	vpcmpgtq %ymm5, %ymm0, %ymm6
	vpsubq	%ymm6, %ymm1, %ymm1	/* base -= (-1) when value<key  */
	vmovdqu	%ymm1, (%r8,%r10,8)

	addq	$4, %r10
	cmpq	%r9, %r10
	jb	.Lvec

/* ----------------------- scalar remainder ---------------------- */
.Ltail:
	cmpq	%rdx, %r10
	jae	.Ldone
.Ltloop:
	movq	(%rcx,%r10,8), %r12	/* key                          */
	xorl	%eax, %eax		/* base = 0                     */
	movq	%rdi, %r13		/* len = n                      */
	cmpq	$1, %r13
	jbe	.Ltfin
.Ltin:
	movq	%r13, %rbx
	shrq	$1, %rbx		/* half                         */
	leaq	(%rax,%rbx), %r14	/* base + half                  */
	movq	-8(%rsi,%r14,8), %r15	/* sorted[base+half-1]          */
	subq	%rbx, %r13		/* len -= half                  */
	cmpq	%r12, %r15
	cmovl	%r14, %rax		/* if (value < key) base += half*/
	cmpq	$1, %r13
	ja	.Ltin
.Ltfin:
	movq	(%rsi,%rax,8), %r15	/* sorted[base]                 */
	xorl	%r14d, %r14d
	cmpq	%r12, %r15
	setl	%r14b
	addq	%r14, %rax
	movq	%rax, (%r8,%r10,8)
	incq	%r10
	cmpq	%rdx, %r10
	jb	.Ltloop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

/* defensive: n <= 0  ->  all answers are 0 */
.Lzero:
	movq	$0, (%r8,%r10,8)
	incq	%r10
	cmpq	%rdx, %r10
	jb	.Lzero
	jmp	.Ldone

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
