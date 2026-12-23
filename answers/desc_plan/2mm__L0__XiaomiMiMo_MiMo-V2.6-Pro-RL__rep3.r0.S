/* ------------------------------------------------------------------
   void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   tmp[i][j] = sum_k alpha*A[i][k]*B[k][j]
   D[i][l]   = beta*D[i][l] + sum_k tmp[i][k]*C[k][l]

   Row-major, double precision.  x86-64 System V, GNU assembler, AT&T.
   SSE2 / AVX / AVX2 only (no AVX-512, no FMA), no calls.
   ------------------------------------------------------------------ */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* ---- prologue: 6 callee-saved registers ------------------- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* stack args moved up by 48 bytes: B=[rsp+56], C=[rsp+64], D=[rsp+72] */

	/* ---- argument relocation and byte strides ----------------- */
	movq	%rdi, %rbx		/* rbx = ni                        */
	leaq	(,%rsi,8), %r12		/* r12 = 8*nj  (B and tmp row step)*/
	leaq	(,%rdx,8), %r13		/* r13 = 8*nk  (A row step)        */
	leaq	(,%rcx,8), %r14		/* r14 = 8*nl  (C and D row step)  */
	movq	%r8, %r15		/* r15 = tmp base, kept for both   */
					/*      phases                     */
	movq	%r9, %rdi		/* rdi = A  (a_row, phase 1)       */
	movq	56(%rsp), %r10		/* r10 = B  base                   */
	/* xmm0 = alpha, xmm1 = beta:  read-only for the whole function */

	/* ============================================================
	   Phase 1 :  tmp[i][j] = 0; tmp[i][j] += alpha*A[i][k]*B[k][j]
	   Vector direction: j (column of B / of tmp)
	   ============================================================ */
	movq	%rbx, %rbp		/* i down-counter                  */
	movq	%r15, %rsi		/* rsi = t_row = tmp + i*8*nj      */

.Lp1_i:
	movq	%r12, %r9
	andq	$-32, %r9		/* main_bytes = (8*nj) & ~31       */
	xorl	%ecx, %ecx		/* byte offset inside the row      */
	testq	%r9, %r9
	je	.Lp1_tail2		/* nj & ~3 == 0 : only tails       */

	/* -------- 4-lane blocks (4 doubles, 32 bytes) ------------- */
.Lp1_j4:
	vxorpd	%ymm2, %ymm2, %ymm2	/* acc = 0.0                       */
	movq	%rdi, %r11		/* pA = a_row                      */
	leaq	(%r10,%rcx), %rax	/* pB = B + joff                   */
	movq	%r13, %r8		/* k byte counter = 8*nk           */
.Lp1_k4:
	vmovsd	(%r11), %xmm3		/* A[i][k]                         */
	vmulsd	%xmm3, %xmm0, %xmm3	/* alpha * A[i][k]   (1 rounding)  */
	vbroadcastsd	%xmm3, %ymm3	/* 4 equal lanes                   */
	vmovupd	(%rax), %ymm4		/* B[k][j..j+3]  (unaligned)       */
	vmulpd	%ymm4, %ymm3, %ymm4	/* (alpha*A) * B   (1 rounding)    */
	vaddpd	%ymm4, %ymm2, %ymm2	/* acc += prod                     */
	addq	$8, %r11		/* pA -> A[i][k+1]                 */
	addq	%r12, %rax		/* pB -> B[k+1][j]                 */
	subq	$8, %r8
	jnz	.Lp1_k4			/* nk >= 1                         */
	vmovupd	%ymm2, (%rsi,%rcx)	/* tmp[i][j..j+3]                  */
	addq	$32, %rcx
	cmpq	%r9, %rcx
	jb	.Lp1_j4

	/* -------- 2-lane tail and 1-lane tail --------------------- */
.Lp1_tail2:
	movq	%r12, %r8
	andq	$31, %r8		/* L = (8*nj) & 31                  */
	cmpq	$16, %r8
	jb	.Lp1_tail1_test
	vxorpd	%xmm2, %xmm2, %xmm2
	movq	%rdi, %r11
	leaq	(%r10,%rcx), %rax
	movq	%r13, %r9		/* k counter (r9 free here)         */
.Lp1_k2:
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm3
	vbroadcastsd	%xmm3, %ymm3	/* [t,t] in xmm3                    */
	vmovupd	(%rax), %xmm4		/* 2 B elements                     */
	vmulpd	%xmm4, %xmm3, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	addq	$8, %r11
	addq	%r12, %rax
	subq	$8, %r9
	jnz	.Lp1_k2
	vmovupd	%xmm2, (%rsi,%rcx)
	addq	$16, %rcx

.Lp1_tail1_test:
	testq	$8, %r8
	je	.Lp1_row_done
	vxorpd	%xmm2, %xmm2, %xmm2
	movq	%rdi, %r11
	leaq	(%r10,%rcx), %rax
	movq	%r13, %r9
.Lp1_k1:
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm3	/* alpha * A[i][k]                  */
	vmulsd	(%rax), %xmm3, %xmm3	/* * B[k][j]                        */
	vaddsd	%xmm3, %xmm2, %xmm2	/* acc += prod                      */
	addq	$8, %r11
	addq	%r12, %rax
	subq	$8, %r9
	jnz	.Lp1_k1
	vmovsd	%xmm2, (%rsi,%rcx)

.Lp1_row_done:
	addq	%r13, %rdi		/* a_row += 8*nk                    */
	addq	%r12, %rsi		/* t_row += 8*nj                    */
	decq	%rbp
	jnz	.Lp1_i

	/* ============================================================
	   Phase 2 :  D[i][l] = beta*D[i][l] + sum_k tmp[i][k]*C[k][l]
	   Vector direction: l (column of C / of D)
	   ============================================================ */
	vbroadcastsd	%xmm1, %ymm8	/* ymm8 = [beta,beta,beta,beta]     */
	movq	64(%rsp), %rdx		/* rdx = C  base                    */
	movq	72(%rsp), %rdi		/* rdi = D  base (d_row)            */
	movq	%rbx, %rbp		/* i down-counter                   */
	movq	%r15, %rsi		/* rsi = t_row = tmp + i*8*nj       */

.Lp2_i:
	movq	%r14, %r9
	andq	$-32, %r9		/* main_bytes = (8*nl) & ~31        */
	xorl	%ecx, %ecx
	testq	%r9, %r9
	je	.Lp2_tail2

	/* -------- 4-lane blocks ----------------------------------- */
.Lp2_l4:
	vmovupd	(%rdi,%rcx), %ymm2	/* D[i][l..l+3]  (unaligned)        */
	vmulpd	%ymm8, %ymm2, %ymm2	/* *= beta   (one rounding)         */
	movq	%rsi, %r11		/* pT = tmp row                     */
	leaq	(%rdx,%rcx), %rax	/* pC = C + loff                    */
	movq	%r12, %r8		/* k counter = 8*nj                 */
.Lp2_k4:
	vbroadcastsd	(%r11), %ymm3	/* tmp[i][k] -> 4 lanes             */
	vmovupd	(%rax), %ymm4		/* C[k][l..l+3]                     */
	vmulpd	%ymm4, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$8, %r11		/* pT -> tmp[i][k+1]                */
	addq	%r14, %rax		/* pC -> C[k+1][l]                  */
	subq	$8, %r8
	jnz	.Lp2_k4			/* nj >= 1                          */
	vmovupd	%ymm2, (%rdi,%rcx)
	addq	$32, %rcx
	cmpq	%r9, %rcx
	jb	.Lp2_l4

	/* -------- 2-lane tail and 1-lane tail --------------------- */
.Lp2_tail2:
	movq	%r14, %r8
	andq	$31, %r8		/* L = (8*nl) & 31                  */
	cmpq	$16, %r8
	jb	.Lp2_tail1_test
	vmovupd	(%rdi,%rcx), %xmm2
	vmulpd	%xmm8, %xmm2, %xmm2	/* *= beta (2 lanes)                */
	movq	%rsi, %r11
	leaq	(%rdx,%rcx), %rax
	movq	%r12, %r9
.Lp2_k2:
	vbroadcastsd	(%r11), %ymm3	/* [t,t] in xmm3                    */
	vmovupd	(%rax), %xmm4
	vmulpd	%xmm4, %xmm3, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	addq	$8, %r11
	addq	%r14, %rax
	subq	$8, %r9
	jnz	.Lp2_k2
	vmovupd	%xmm2, (%rdi,%rcx)
	addq	$16, %rcx

.Lp2_tail1_test:
	testq	$8, %r8
	je	.Lp2_row_done
	vmovsd	(%rdi,%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* *= beta                          */
	movq	%rsi, %r11
	leaq	(%rdx,%rcx), %rax
	movq	%r12, %r9
.Lp2_k1:
	vmovsd	(%r11), %xmm3
	vmulsd	(%rax), %xmm3, %xmm3	/* tmp[i][k] * C[k][l]              */
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %r11
	addq	%r14, %rax
	subq	$8, %r9
	jnz	.Lp2_k1
	vmovsd	%xmm2, (%rdi,%rcx)

.Lp2_row_done:
	addq	%r12, %rsi		/* t_row += 8*nj                    */
	addq	%r14, %rdi		/* d_row += 8*nl                    */
	decq	%rbp
	jnz	.Lp2_i

	/* ---- epilogue --------------------------------------------- */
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
