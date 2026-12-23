/* gemver.s : x86-64 AVX implementation of gemver (System V, AT&T syntax) */

	.file	"gemver.s"
	.text
	.globl	gemver
	.type	gemver, @function

	.p2align	4
gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* after 6 pushes: 56(%rsp)=w, 64(%rsp)=x, 72(%rsp)=y, 80(%rsp)=z */
	movq	%rdi, %r12		/* r12 = n                    */
	movq	%rsi, %r13		/* r13 = A                    */
	leaq	(,%rdi,8), %rbx		/* rbx = 8*n  (row stride)    */
	movq	64(%rsp), %r14		/* r14 = x                    */
	movq	56(%rsp), %r15		/* r15 = w                    */
	movq	72(%rsp), %rbp		/* rbp = y                    */

	vmovapd	%xmm0, %xmm15		/* xmm15 = alpha              */
	vmovapd	%xmm1, %xmm14		/* xmm14 = beta               */
	vmovddup %xmm1, %xmm13		/* [beta, beta]               */
	vinsertf128 $1, %xmm13, %ymm13, %ymm13	/* ymm13 = [beta x4] */

	movq	%r12, %r11
	andq	$-4, %r11		/* r11 = nvec = n & ~3        */

	/***********************************************
	 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	 *   %rdx = u1 (adv.), %r8 = u2 (adv.)
	 *   %rcx = v1, %r9 = v2, %r10 = current row of A
	 ***********************************************/
	xorq	%rsi, %rsi		/* i = 0 */
	movq	%r13, %r10		/* row pointer */
.Lp1_row:
	cmpq	%r12, %rsi
	jae	.Lp1_done

	vbroadcastsd (%rdx), %ymm1	/* [u1[i]] x 4 */
	vbroadcastsd (%r8), %ymm2	/* [u2[i]] x 4 */
	vmovsd	(%rdx), %xmm7		/* u1[i] */
	vmovsd	(%r8), %xmm8		/* u2[i] */
	addq	$8, %rdx
	addq	$8, %r8

	xorq	%rdi, %rdi		/* j = 0 */
	cmpq	%r11, %rdi
	jae	.Lp1_tail
.Lp1_vec:
	vmovupd (%rcx,%rdi,8), %ymm3		/* v1[j..j+3] */
	vmovupd (%r9,%rdi,8), %ymm4		/* v2[j..j+3] */
	vmulpd	%ymm3, %ymm1, %ymm5		/* u1[i]*v1[] */
	vmulpd	%ymm4, %ymm2, %ymm6		/* u2[i]*v2[] */
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd (%r10,%rdi,8), %ymm0		/* A[i][j..] */
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rdi,8)
	addq	$4, %rdi
	cmpq	%r11, %rdi
	jb	.Lp1_vec
.Lp1_tail:
	cmpq	%r12, %rdi
	jae	.Lp1_next
.Lp1_tail_loop:
	vmovsd	(%rcx,%rdi,8), %xmm3
	vmulsd	%xmm7, %xmm3, %xmm3		/* u1[i]*v1[j] */
	vmovsd	(%r9,%rdi,8), %xmm4
	vmulsd	%xmm8, %xmm4, %xmm4		/* u2[i]*v2[j] */
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	(%r10,%rdi,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%rdi,8)
	addq	$1, %rdi
	cmpq	%r12, %rdi
	jb	.Lp1_tail_loop
.Lp1_next:
	addq	%rbx, %r10
	addq	$1, %rsi
	jmp	.Lp1_row
.Lp1_done:

	/*******************************************************
	 * Phase 2: x[j] += beta * sum_i A[i][j]*y[i]  (row axpy)
	 *          then x[j] += z[j]
	 *******************************************************/
	xorq	%rsi, %rsi
	movq	%r13, %r10
.Lp2_row:
	cmpq	%r12, %rsi
	jae	.Lp2_z

	vbroadcastsd (%rbp), %ymm1	/* [y[i]] x 4 */
	vmulpd	%ymm13, %ymm1, %ymm1	/* [beta*y[i]] x 4 */
	vmulsd	(%rbp), %xmm14, %xmm9	/* beta*y[i] */
	addq	$8, %rbp

	xorq	%rdi, %rdi
	cmpq	%r11, %rdi
	jae	.Lp2_tail
.Lp2_vec:
	vmovupd (%r10,%rdi,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd (%r14,%rdi,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rdi,8)
	addq	$4, %rdi
	cmpq	%r11, %rdi
	jb	.Lp2_vec
.Lp2_tail:
	cmpq	%r12, %rdi
	jae	.Lp2_next
.Lp2_tail_loop:
	vmovsd	(%r10,%rdi,8), %xmm3
	vmulsd	%xmm9, %xmm3, %xmm3
	vaddsd	(%r14,%rdi,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rdi,8)
	addq	$1, %rdi
	cmpq	%r12, %rdi
	jb	.Lp2_tail_loop
.Lp2_next:
	addq	%rbx, %r10
	addq	$1, %rsi
	jmp	.Lp2_row

.Lp2_z:
	movq	80(%rsp), %rax		/* rax = z */
	xorq	%rdi, %rdi
	cmpq	%r11, %rdi
	jae	.Lp2_ztail
.Lp2_zvec:
	vmovupd (%rax,%rdi,8), %ymm3
	vmovupd (%r14,%rdi,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rdi,8)
	addq	$4, %rdi
	cmpq	%r11, %rdi
	jb	.Lp2_zvec
.Lp2_ztail:
	cmpq	%r12, %rdi
	jae	.Lp3_start
.Lp2_ztail_loop:
	vmovsd	(%r14,%rdi,8), %xmm3
	vaddsd	(%rax,%rdi,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rdi,8)
	addq	$1, %rdi
	cmpq	%r12, %rdi
	jb	.Lp2_ztail_loop

	/*******************************************************
	 * Phase 3: w[i] += alpha * dot(A[i][:], x)
	 *******************************************************/
.Lp3_start:
	xorq	%rsi, %rsi
	movq	%r13, %r10
.Lp3_row:
	cmpq	%r12, %rsi
	jae	.Lp3_done

	vxorpd	%ymm7, %ymm7, %ymm7	/* vector accumulator */
	vxorpd	%xmm9, %xmm9, %xmm9	/* scalar tail accumulator */

	xorq	%rdi, %rdi
	cmpq	%r11, %rdi
	jae	.Lp3_tail
.Lp3_vec:
	vmovupd (%r10,%rdi,8), %ymm3
	vmovupd (%r14,%rdi,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	addq	$4, %rdi
	cmpq	%r11, %rdi
	jb	.Lp3_vec
.Lp3_tail:
	cmpq	%r12, %rdi
	jae	.Lp3_reduce
.Lp3_tail_loop:
	vmovsd	(%r10,%rdi,8), %xmm3
	vmulsd	(%r14,%rdi,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm9, %xmm9	/* keep ymm7 lanes intact */
	addq	$1, %rdi
	cmpq	%r12, %rdi
	jb	.Lp3_tail_loop
.Lp3_reduce:
	vextractf128 $1, %ymm7, %xmm8		/* lanes 2,3 */
	vaddpd	%xmm8, %xmm7, %xmm7		/* [l0+l2, l1+l3] */
	vhaddpd	%xmm7, %xmm7, %xmm7		/* full sum */
	vaddsd	%xmm9, %xmm7, %xmm7		/* plus scalar tail */
	vmulsd	%xmm15, %xmm7, %xmm7		/* alpha * sum */
	vaddsd	(%r15,%rsi,8), %xmm7, %xmm7
	vmovsd	%xmm7, (%r15,%rsi,8)

	addq	%rbx, %r10
	addq	$1, %rsi
	jmp	.Lp3_row

.Lp3_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
