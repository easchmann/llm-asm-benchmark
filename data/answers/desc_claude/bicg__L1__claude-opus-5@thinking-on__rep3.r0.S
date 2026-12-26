/* call-id: 139689 */
/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)

   rdi = m
   rsi = n
   rdx = A        (n x m, row-major)
   rcx = s        (m elements, output)
   r8  = q        (n elements, output)
   r9  = p        (m elements)
   8(%rsp) = r    (n elements)
*/

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r15		/* r pointer (6 pushes + ret addr) */

	/* trip counts for the vector loops over j */
	movq	%rdi, %r11
	andq	$-8, %r11		/* m rounded down to multiple of 8 */
	movq	%rdi, %r14
	andq	$-4, %r14		/* m rounded down to multiple of 4 */

/* ---------------- s[0..m-1] = 0 ---------------- */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	cmpq	%r14, %rax
	jge	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r14, %rax
	jl	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rax
	jge	.Lzero_done
.Lzero_scalar:
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lzero_scalar
.Lzero_done:

/* ---------------- main loop over rows i ---------------- */
	xorq	%rbx, %rbx		/* i = 0 */
	movq	%rdx, %r12		/* row pointer = A + i*m */
	leaq	0(,%rdi,8), %r13	/* row stride in bytes = m*8 */

	testq	%rsi, %rsi
	jle	.Ldone

.Li_loop:
	vbroadcastsd (%r15,%rbx,8), %ymm3	/* r[i] broadcast */
	vxorpd	%ymm1, %ymm1, %ymm1		/* acc0 for q[i] */
	vxorpd	%ymm6, %ymm6, %ymm6		/* acc1 for q[i] */
	xorq	%rax, %rax			/* j = 0 */

	cmpq	%r11, %rax
	jge	.Lj4_check

/* ---- 8 doubles per iteration ---- */
.Lj8_loop:
	vmovupd	(%r12,%rax,8), %ymm2
	vmovupd	32(%r12,%rax,8), %ymm7

	vmulpd	(%r9,%rax,8), %ymm2, %ymm4	/* A*p */
	vmulpd	32(%r9,%rax,8), %ymm7, %ymm5
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm6, %ymm6

	vmulpd	%ymm3, %ymm2, %ymm2		/* r[i]*A */
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	(%rcx,%rax,8), %ymm2, %ymm2
	vaddpd	32(%rcx,%rax,8), %ymm7, %ymm7
	vmovupd	%ymm2, (%rcx,%rax,8)
	vmovupd	%ymm7, 32(%rcx,%rax,8)

	addq	$8, %rax
	cmpq	%r11, %rax
	jl	.Lj8_loop

.Lj4_check:
	vaddpd	%ymm6, %ymm1, %ymm1

	cmpq	%r14, %rax
	jge	.Lj_reduce

/* ---- one 4-double block (m mod 8 >= 4) ---- */
.Lj4_loop:
	vmovupd	(%r12,%rax,8), %ymm2
	vmulpd	(%r9,%rax,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	(%rcx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r14, %rax
	jl	.Lj4_loop

/* ---- horizontal reduction of the q accumulator ---- */
.Lj_reduce:
	vextractf128 $1, %ymm1, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1		/* xmm1[0] = partial sum */

/* ---- scalar remainder over j ---- */
	cmpq	%rdi, %rax
	jge	.Lj_store
.Ljs_loop:
	vmovsd	(%r12,%rax,8), %xmm2
	vmovsd	(%r9,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%rcx,%rax,8), %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ljs_loop

.Lj_store:
	vmovsd	%xmm1, (%r8,%rbx,8)		/* q[i] */

	addq	%r13, %r12			/* next row */
	incq	%rbx
	cmpq	%rsi, %rbx
	jl	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
