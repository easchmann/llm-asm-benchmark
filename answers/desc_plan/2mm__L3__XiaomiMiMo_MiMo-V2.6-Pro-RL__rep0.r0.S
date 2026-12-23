/* mm2: D = beta * D + alpha * ((A*B) * C),  all row-major, SysV AMD64 */

	.text
	.globl	mm2
	.type	mm2, @function
	.align	16
mm2:

/* ------------------------------------------------------------------
 * prologue / argument setup
 * ------------------------------------------------------------------ */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* after the six pushes the stack arguments live at
	   B = 56(%rsp),  C = 64(%rsp),  D = 72(%rsp)                            */

	movq	%r9, %rbx		/* rbx = A  (row pointer in pass 1)   */
	movq	56(%rsp), %rbp		/* rbp = B  (base)                    */
	movq	%r8, %r12		/* r12 = tmp (base)                   */
	movq	%rdi, %r13		/* r13 = ni                           */
	movq	%rsi, %r14
	shlq	$3, %r14		/* r14 = nj*8  (B/tmp row stride)     */
	movq	%rcx, %r15
	shlq	$3, %r15		/* r15 = nl*8  (C/D row stride)       */

	/* packed (4-wide) copies of alpha and beta:  ymm14 = alpha, ymm15 = beta */
	vmovddup	%xmm0, %xmm14
	vinsertf128	$1, %xmm14, %ymm14, %ymm14
	vmovddup	%xmm1, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15

	movq	%rdx, %r9		/* r9  = nk (element count)           */
	movq	%rdx, %r11
	shlq	$3, %r11		/* r11 = nk*8 (A row stride)          */
	movq	%r14, %r8
	andq	$-32, %r8		/* r8  = 32*floor(nj/4)               */

	movq	%r12, %rdi		/* rdi = current row of tmp           */
	movq	%r13, %r10		/* r10 = i loop counter               */

/* ==================================================================
 * pass 1 :  tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
 * ================================================================== */
.Lp1_row:
	xorl	%esi, %esi		/* byte offset of the current j block */
	testq	%r8, %r8		/* no full 4-wide block if nj < 4     */
	jz	.Lp1_tail

	/* ---- 4-wide blocks (32 bytes) ---- */
.Lp1_vec:
	vxorpd	%ymm3, %ymm3, %ymm3	/* accumulator                        */
	movq	%rbx, %rax		/* A element pointer                  */
	leaq	(%rbp,%rsi), %rcx	/* B block pointer                    */
	movq	%r9, %rdx		/* k counter                          */
.Lp1_vk:
	vbroadcastsd	(%rax), %ymm2	/* A(i,k) -> all lanes                */
	vmovupd	(%rcx), %ymm1		/* B(k,j..j+3)                        */
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	addq	$8, %rax
	addq	%r14, %rcx		/* next row of B                      */
	decq	%rdx
	jnz	.Lp1_vk
	vmulpd	%ymm14, %ymm3, %ymm3	/* * alpha                            */
	vmovupd	%ymm3, (%rdi,%rsi)
	addq	$32, %rsi
	cmpq	%r8, %rsi
	jb	.Lp1_vec

	/* ---- tail of the row: at most 3 elements ---- */
.Lp1_tail:
	movq	%r8, %rsi		/* offset = 32*floor(nj/4)*...        */
	cmpq	%r14, %rsi
	jae	.Lp1_next_row
	leaq	16(%rsi), %rax
	cmpq	%r14, %rax
	ja	.Lp1_s1			/* fewer than 16 bytes left -> scalar */

	/* 2-wide block (16 bytes) */
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%rbx, %rax
	leaq	(%rbp,%rsi), %rcx
	movq	%r9, %rdx
.Lp1_t2k:
	vmovddup (%rax), %xmm2		/* A(i,k) -> both lanes               */
	vmovupd	(%rcx), %xmm1		/* B(k,j..j+1)                        */
	vmulpd	%xmm1, %xmm2, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	addq	$8, %rax
	addq	%r14, %rcx
	decq	%rdx
	jnz	.Lp1_t2k
	vmulpd	%xmm14, %xmm3, %xmm3
	vmovupd	%xmm3, (%rdi,%rsi)
	addq	$16, %rsi
	cmpq	%r14, %rsi
	jae	.Lp1_next_row

	/* scalar block (8 bytes) */
.Lp1_s1:
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%rbx, %rax
	leaq	(%rbp,%rsi), %rcx
	movq	%r9, %rdx
.Lp1_t1k:
	vmovsd	(%rax), %xmm2
	vmulsd	(%rcx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	addq	$8, %rax
	addq	%r14, %rcx
	decq	%rdx
	jnz	.Lp1_t1k
	vmulsd	%xmm14, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi,%rsi)

.Lp1_next_row:
	addq	%r11, %rbx		/* next row of A                      */
	addq	%r14, %rdi		/* next row of tmp                    */
	decq	%r10
	jnz	.Lp1_row

/* ==================================================================
 * pass 2 :  D(i,l) = beta * D(i,l) + sum_j tmp(i,j) * C(j,l)
 * ================================================================== */
	movq	64(%rsp), %rbp		/* rbp = C base                       */
	movq	72(%rsp), %r11		/* r11 = D base                       */
	movq	%r15, %r8
	andq	$-32, %r8		/* r8  = 32*floor(nl/4)               */
	movq	%r14, %r9
	shrq	$3, %r9			/* r9  = nj (j reduction count)       */
	movq	%r12, %rbx		/* rbx = current row of tmp           */
	movq	%r11, %rdi		/* rdi = current row of D             */
	movq	%r13, %r10		/* r10 = i loop counter               */

.Lp2_row:
	xorl	%esi, %esi		/* byte offset of the current l block */
	testq	%r8, %r8		/* no full 4-wide block if nl < 4     */
	jz	.Lp2_tail

	/* ---- 4-wide blocks (32 bytes) ---- */
.Lp2_vec:
	vxorpd	%ymm3, %ymm3, %ymm3	/* accumulator of tmp*C               */
	movq	%rbx, %rax		/* tmp element pointer                */
	leaq	(%rbp,%rsi), %rcx	/* C block pointer                    */
	movq	%r9, %rdx		/* j counter                          */
.Lp2_vk:
	vbroadcastsd	(%rax), %ymm2	/* tmp(i,j) -> all lanes              */
	vmovupd	(%rcx), %ymm1		/* C(j,l..l+3)                        */
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	addq	$8, %rax
	addq	%r15, %rcx		/* next row of C                      */
	decq	%rdx
	jnz	.Lp2_vk
	vmovupd	(%rdi,%rsi), %ymm0	/* D(i,l..l+3)                        */
	vmulpd	%ymm15, %ymm0, %ymm0	/* * beta                             */
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rsi)
	addq	$32, %rsi
	cmpq	%r8, %rsi
	jb	.Lp2_vec

	/* ---- tail of the row: at most 3 elements ---- */
.Lp2_tail:
	movq	%r8, %rsi
	cmpq	%r15, %rsi
	jae	.Lp2_next_row
	leaq	16(%rsi), %rax
	cmpq	%r15, %rax
	ja	.Lp2_s1			/* fewer than 16 bytes left -> scalar */

	/* 2-wide block (16 bytes) */
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%rbx, %rax
	leaq	(%rbp,%rsi), %rcx
	movq	%r9, %rdx
.Lp2_t2k:
	vmovddup (%rax), %xmm2		/* tmp(i,j) -> both lanes             */
	vmovupd	(%rcx), %xmm1		/* C(j,l..l+1)                        */
	vmulpd	%xmm1, %xmm2, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	addq	$8, %rax
	addq	%r15, %rcx
	decq	%rdx
	jnz	.Lp2_t2k
	vmovupd	(%rdi,%rsi), %xmm0
	vmulpd	%xmm15, %xmm0, %xmm0
	vaddpd	%xmm3, %xmm0, %xmm0
	vmovupd	%xmm0, (%rdi,%rsi)
	addq	$16, %rsi
	cmpq	%r15, %rsi
	jae	.Lp2_next_row

	/* scalar block (8 bytes) */
.Lp2_s1:
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%rbx, %rax
	leaq	(%rbp,%rsi), %rcx
	movq	%r9, %rdx
.Lp2_t1k:
	vmovsd	(%rax), %xmm2
	vmulsd	(%rcx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	addq	$8, %rax
	addq	%r15, %rcx
	decq	%rdx
	jnz	.Lp2_t1k
	vmovsd	(%rdi,%rsi), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rsi)

.Lp2_next_row:
	addq	%r14, %rbx		/* next row of tmp                    */
	addq	%r15, %rdi		/* next row of D                      */
	decq	%r10
	jnz	.Lp2_row

/* ------------------------------------------------------------------
 * epilogue
 * ------------------------------------------------------------------ */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
