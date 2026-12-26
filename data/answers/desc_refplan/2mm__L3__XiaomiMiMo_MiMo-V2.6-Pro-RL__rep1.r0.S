/* mm2.S  -  tmp = alpha * A * B;  D = beta * D + tmp * C
   x86-64, System V ABI, AT&T syntax, GNU assembler.
   Matrix operands are row-major; element (i,j) of a matrix with c columns
   lives at index i*c + j.  Uses AVX (256-bit) unaligned loads/stores,
   separate mul and add (no FMA), and no external calls.
*/

	.file	"mm2.S"
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* Arguments:
	     rdi = ni,  rsi = nj,  rdx = nk,  rcx = nl
	     xmm0 = alpha,  xmm1 = beta
	     r8 = tmp,  r9 = A
	     B, C, D on the stack: 8(%rsp), 16(%rsp), 24(%rsp) at entry.
	*/
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* 6 pushes = 48 bytes -> B/C/D now at 56/64/72 (%rsp) */
	movq	56(%rsp), %r10		/* r10 = B */
	movq	64(%rsp), %r11		/* r11 = C */
	movq	72(%rsp), %r12		/* r12 = D */

	/* =============== Phase 1: tmp = alpha * A * B =============== */
	movq	%r9, %r14		/* r14 = row pointer into A   */
	movq	%r8, %r13		/* r13 = row pointer into tmp */
	movq	%rsi, %r9
	andq	$-4, %r9		/* r9 = nj & ~3 (vector length) */
	movq	%rdi, %rbx		/* rbx = rows left */

.Lp1_row:
	/* --- zero row i of tmp --- */
	vxorpd	%ymm5, %ymm5, %ymm5
	xorq	%rax, %rax		/* j = 0 */
.Lp1_zvec:
	cmpq	%r9, %rax
	jae	.Lp1_zsca
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zvec
.Lp1_zsca:
	cmpq	%rsi, %rax
	jae	.Lp1_zend
.Lp1_zloop:
	vmovsd	%xmm5, (%r13,%rax,8)	/* store +0.0 */
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lp1_zloop
.Lp1_zend:

	/* --- for k = 0 .. nk-1 --- */
	xorq	%rbp, %rbp		/* k = 0 */
	movq	%r10, %r15		/* r15 = row pointer into B */
.Lp1_k:
	cmpq	%rdx, %rbp
	jae	.Lp1_kend

	vmovsd	(%r14,%rbp,8), %xmm2	/* A[i][k] */
	vmulsd	%xmm0, %xmm2, %xmm2	/* s = alpha * A[i][k] */
	vbroadcastsd	%xmm2, %ymm2	/* broadcast s */

	/* vector part: j = 0 .. (nj & ~3) - 1 step 4 */
	xorq	%rax, %rax
.Lp1_jvec:
	cmpq	%r9, %rax
	jae	.Lp1_jsca
	vmovupd	(%r15,%rax,8), %ymm4	/* B[k][j..j+3] */
	vmovupd	(%r13,%rax,8), %ymm5	/* tmp[i][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm5, %ymm4, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jvec

	/* scalar tail */
.Lp1_jsca:
	cmpq	%rsi, %rax
	jae	.Lp1_jend
.Lp1_jloop:
	vmovsd	(%r15,%rax,8), %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lp1_jloop
.Lp1_jend:

	incq	%rbp
	lea	(%r15,%rsi,8), %r15	/* next row of B (stride 8*nj) */
	jmp	.Lp1_k
.Lp1_kend:

	lea	(%r13,%rsi,8), %r13	/* next row of tmp (stride 8*nj) */
	lea	(%r14,%rdx,8), %r14	/* next row of A   (stride 8*nk) */
	decq	%rbx
	jnz	.Lp1_row

	/* =============== Phase 2: D = beta * D + tmp * C =============== */
	vbroadcastsd	%xmm1, %ymm3	/* beta broadcast */
	movq	%r8, %r13		/* r13 = row pointer into tmp */
	movq	%r12, %r14		/* r14 = row pointer into D   */
	movq	%rcx, %r9
	andq	$-4, %r9		/* r9 = nl & ~3 (vector length) */
	movq	%rdi, %rbx		/* rbx = rows left */

.Lp2_row:
	/* --- D row *= beta --- */
	xorq	%rax, %rax
.Lp2_bvec:
	cmpq	%r9, %rax
	jae	.Lp2_bsca
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_bvec
.Lp2_bsca:
	cmpq	%rcx, %rax
	jae	.Lp2_bend
.Lp2_bloop:
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Lp2_bloop
.Lp2_bend:

	/* --- D row += tmp[i][j] * C[j] over j --- */
	xorq	%rbp, %rbp		/* j = 0 */
	movq	%r11, %r15		/* r15 = row pointer into C */
.Lp2_j:
	cmpq	%rsi, %rbp
	jae	.Lp2_jend

	vbroadcastsd	(%r13,%rbp,8), %ymm2	/* broadcast tmp[i][j] */

	/* vector part: l = 0 .. (nl & ~3) - 1 step 4 */
	xorq	%rax, %rax
.Lp2_lvec:
	cmpq	%r9, %rax
	jae	.Lp2_lsca
	vmovupd	(%r15,%rax,8), %ymm4	/* C[j][l..l+3] */
	vmovupd	(%r14,%rax,8), %ymm5	/* D[i][l..l+3] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm5, %ymm4, %ymm5
	vmovupd	%ymm5, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lvec

	/* scalar tail */
.Lp2_lsca:
	cmpq	%rcx, %rax
	jae	.Lp2_lend
.Lp2_lloop:
	vmovsd	(%r15,%rax,8), %xmm4
	vmovsd	(%r14,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Lp2_lloop
.Lp2_lend:

	incq	%rbp
	lea	(%r15,%rcx,8), %r15	/* next row of C (stride 8*nl) */
	jmp	.Lp2_j
.Lp2_jend:

	lea	(%r13,%rsi,8), %r13	/* next row of tmp (stride 8*nj) */
	lea	(%r14,%rcx,8), %r14	/* next row of D   (stride 8*nl) */
	decq	%rbx
	jnz	.Lp2_row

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
