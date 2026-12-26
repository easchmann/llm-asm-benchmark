/* mm3.S - Matrix multiplication G = (A B)(C D) using AVX2 */
#include <asm/assembler.h>

/* Macro for matrix multiplication C = A * B
 * Inputs (must be in these registers before invocation):
 *   %r12 = M (rows of A and C)
 *   %r13 = N (columns of B and C)
 *   %r14 = K (columns of A / rows of B)
 *   %rbx = B_ptr (base pointer of B)
 *   %r8  = C_ptr (base pointer of output C)
 *   %rax = A_row (initialized to A_ptr)
 *   %rcx = C_row (initialized to C_ptr)
 * Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r9, %r10, %r11, %ymm0, %ymm1, %ymm2, %xmm0, %xmm1
 * Preserves: %r12-%r15, %rbx, %r8, %r13, %r14
 */
.macro MATMUL
.row_loop_\%=:
	testq	%r12, %r12
	jz	.row_done_\%=

	/* Compute block count (N/4) and remainder (N%4) for this row */
	movq	%r13, %r10
	shrq	$2, %r10		/* %r10 = block_count */
	movq	%r13, %r11
	andq	$3, %r11		/* %r11 = remainder */

	/* Start of column blocks in this row */
	movq	%rcx, %rdx		/* %rdx = C_col */

	testq	%r10, %r10
	jz	.remainder_loop_\%=

.block_loop_\%=:
	/* Initialize k-loop */
	movq	%r14, %r9		/* %r9 = k_counter */
	movq	%rax, %rsi		/* %rsi = A_elem */

	/* B_col = B_ptr + (C_col - C_row) */
	movq	%rdx, %rdi
	subq	%rcx, %rdi
	addq	%rbx, %rdi		/* %rdi = B_col */

	vxorpd	%ymm0, %ymm0, %ymm0	/* zero accumulator */

.k_loop_\%=:
	vmovsd	(%rsi), %xmm1		/* load scalar a */
	vbroadcastsd %xmm1, %ymm1	/* broadcast a to ymm1 */
	vmovupd	(%rdi), %ymm2		/* load 4 doubles from B */
	vfmadd231pd %ymm2, %ymm1, %ymm0	/* acc += a * b */

	addq	$8, %rsi		/* next element in A row */
	leaq	(%rdi,%r13,8), %rdi	/* B_col += N*8 */
	decq	%r9
	jnz	.k_loop_\%=

	vmovupd	%ymm0, (%rdx)		/* store 4 results */

	addq	$32, %rdx		/* next column block (4*8) */
	decq	%r10
	jnz	.block_loop_\%=

.remainder_loop_\%=:
	testq	%r11, %r11
	jz	.next_row_\%=

	movq	%r11, %r10		/* %r10 = remainder counter */

.rem_col_loop_\%=:
	movq	%rax, %rsi		/* A_elem = A_row */

	/* B_col for this column */
	movq	%rdx, %rdi
	subq	%rcx, %rdi
	addq	%rbx, %rdi

	vxorpd	%xmm0, %xmm0, %xmm0	/* zero scalar accumulator */
	movq	%r14, %r9		/* k_counter */

.rem_k_loop_\%=:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rsi
	leaq	(%rdi,%r13,8), %rdi
	decq	%r9
	jnz	.rem_k_loop_\%=

	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%r10
	jnz	.rem_col_loop_\%=

.next_row_\%=:
	/* Advance to next row */
	leaq	(%rax,%r14,8), %rax	/* A_row += K*8 */
	leaq	(%rcx,%r13,8), %rcx	/* C_row += N*8 */
	decq	%r12
	jnz	.row_loop_\%=

.row_done_\%=:
.endm

/* ==================== mm3 function ==================== */
.section .text
.balign 16
.globl mm3
.type mm3, @function
mm3:
	/* Prologue: save callee-saved registers and set up frame */
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save register arguments (first 6) to stack frame */
	movq	%rdi, -48(%rbp)		/* ni */
	movq	%rsi, -56(%rbp)		/* nj */
	movq	%rdx, -64(%rbp)		/* nk */
	movq	%rcx, -72(%rbp)		/* nl */
	movq	%r8,  -80(%rbp)		/* nm */
	movq	%r9,  -88(%rbp)		/* E */

	/* Stack arguments (7th-12th) are at fixed offsets from %rbp:
	 *  16(%rbp) = A
	 *  24(%rbp) = B
	 *  32(%rbp) = F
	 *  40(%rbp) = C
	 *  48(%rbp) = D
	 *  56(%rbp) = G
	 */

	/* ------------------------------------------------------------------ */
	/* 1) E = A * B  (ni x nk) * (nk x nj) -> (ni x nj) */
	movq	-48(%rbp), %r12		/* M = ni */
	movq	-56(%rbp), %r13		/* N = nj */
	movq	-64(%rbp), %r14		/* K = nk */
	movq	16(%rbp), %r15		/* A_ptr */
	movq	24(%rbp), %rbx		/* B_ptr */
	movq	-88(%rbp), %r8		/* C_ptr = E */

	movq	%r15, %rax		/* A_row = A_ptr */
	movq	%r8,  %rcx		/* C_row = C_ptr */
	MATMUL

	/* ------------------------------------------------------------------ */
	/* 2) F = C * D  (nj x nm) * (nm x nl) -> (nj x nl) */
	movq	-56(%rbp), %r12		/* M = nj */
	movq	-72(%rbp), %r13		/* N = nl */
	movq	-80(%rbp), %r14		/* K = nm */
	movq	40(%rbp), %r15		/* A_ptr = C */
	movq	48(%rbp), %rbx		/* B_ptr = D */
	movq	32(%rbp), %r8		/* C_ptr = F */

	movq	%r15, %rax		/* A_row = A_ptr */
	movq	%r8,  %rcx		/* C_row = C_ptr */
	MATMUL

	/* ------------------------------------------------------------------ */
	/* 3) G = E * F  (ni x nj) * (nj x nl) -> (ni x nl) */
	movq	-48(%rbp), %r12		/* M = ni */
	movq	-72(%rbp), %r13		/* N = nl */
	movq	-56(%rbp), %r14		/* K = nj */
	movq	-88(%rbp), %r15		/* A_ptr = E */
	movq	32(%rbp), %rbx		/* B_ptr = F */
	movq	56(%rbp), %r8		/* C_ptr = G */

	movq	%r15, %rax		/* A_row = A_ptr */
	movq	%r8,  %rcx		/* C_row = C_ptr */
	MATMUL

	/* Epilogue: restore callee-saved registers and return */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.size mm3, .-mm3
