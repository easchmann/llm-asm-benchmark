/* sort8.S - x86-64 implementation of sort8 using a 19-step sorting network
 * for groups of 8 long (64-bit) integers. System V AMD64 ABI. */

#include <sys/asm.h>

.text
.globl	sort8
.type	sort8,@function
sort8:
	/* prologue: save callee-saved registers we will use */
	pushq	%rbp
	pushq	%rbx

	/* rdi = n (multiple of 8), rsi = a */
	/* compute number of groups = n / 8 */
	movq	%rdi, %rcx
	shrq	$3, %rcx			/* rcx = group count */
	testq	%rcx, %rcx
	jz	.Ldone			/* n == 0 (should not happen per spec) */

.Lgroup_loop:
	/* load 8 elements from rsi into registers */
	movq	0(%rsi), %rax		/* v[0] */
	movq	8(%rsi), %rcx		/* v[1] */
	movq	16(%rsi), %rdx		/* v[2] */
	movq	24(%rsi), %r8		/* v[3] */
	movq	32(%rsi), %r9		/* v[4] */
	movq	40(%rsi), %r10		/* v[5] */
	movq	48(%rsi), %r11		/* v[6] */
	movq	56(%rsi), %rbx		/* v[7] */

	/* ---- 19 compare-exchange steps ---- */
	/* step 0: (0,1) -> rax, rcx */
	movq	%rax, %rbp
	cmpq	%rcx, %rax
	cmovg	%rcx, %rax
	cmovg	%rbp, %rcx

	/* step 1: (2,3) -> rdx, r8 */
	movq	%rdx, %rbp
	cmpq	%r8, %rdx
	cmovg	%r8, %rdx
	cmovg	%rbp, %r8

	/* step 2: (4,5) -> r9, r10 */
	movq	%r9, %rbp
	cmpq	%r10, %r9
	cmovg	%r10, %r9
	cmovg	%rbp, %r10

	/* step 3: (6,7) -> r11, rbx */
	movq	%r11, %rbp
	cmpq	%rbx, %r11
	cmovg	%rbx, %r11
	cmovg	%rbp, %rbx

	/* step 4: (0,2) -> rax, rdx */
	movq	%rax, %rbp
	cmpq	%rdx, %rax
	cmovg	%rdx, %rax
	cmovg	%rbp, %rdx

	/* step 5: (1,3) -> rcx, r8 */
	movq	%rcx, %rbp
	cmpq	%r8, %rcx
	cmovg	%r8, %rcx
	cmovg	%rbp, %r8

	/* step 6: (4,6) -> r9, r11 */
	movq	%r9, %rbp
	cmpq	%r11, %r9
	cmovg	%r11, %r9
	cmovg	%rbp, %r11

	/* step 7: (5,7) -> r10, rbx */
	movq	%r10, %rbp
	cmpq	%rbx, %r10
	cmovg	%rbx, %r10
	cmovg	%rbp, %rbx

	/* step 8: (1,2) -> rcx, rdx */
	movq	%rcx, %rbp
	cmpq	%rdx, %rcx
	cmovg	%rdx, %rcx
	cmovg	%rbp, %rdx

	/* step 9: (5,6) -> r10, r11 */
	movq	%r10, %rbp
	cmpq	%r11, %r10
	cmovg	%r11, %r10
	cmovg	%rbp, %r11

	/* step 10: (0,4) -> rax, r9 */
	movq	%rax, %rbp
	cmpq	%r9, %rax
	cmovg	%r9, %rax
	cmovg	%rbp, %r9

	/* step 11: (3,7) -> r8, rbx */
	movq	%r8, %rbp
	cmpq	%rbx, %r8
	cmovg	%rbx, %r8
	cmovg	%rbp, %rbx

	/* step 12: (1,5) -> rcx, r10 */
	movq	%rcx, %rbp
	cmpq	%r10, %rcx
	cmovg	%r10, %rcx
	cmovg	%rbp, %r10

	/* step 13: (2,6) -> rdx, r11 */
	movq	%rdx, %rbp
	cmpq	%r11, %rdx
	cmovg	%r11, %rdx
	cmovg	%rbp, %r11

	/* step 14: (1,4) -> rcx, r9 */
	movq	%rcx, %rbp
	cmpq	%r9, %rcx
	cmovg	%r9, %rcx
	cmovg	%rbp, %r9

	/* step 15: (3,6) -> r8, r11 */
	movq	%r8, %rbp
	cmpq	%r11, %r8
	cmovg	%r11, %r8
	cmovg	%rbp, %r11

	/* step 16: (2,4) -> rdx, r9 */
	movq	%rdx, %rbp
	cmpq	%r9, %rdx
	cmovg	%r9, %rdx
	cmovg	%rbp, %r9

	/* step 17: (3,5) -> r8, r10 */
	movq	%r8, %rbp
	cmpq	%r10, %r8
	cmovg	%r10, %r8
	cmovg	%rbp, %r10

	/* step 18: (3,4) -> r8, r9 */
	movq	%r8, %rbp
	cmpq	%r9, %r8
	cmovg	%r9, %r8
	cmovg	%rbp, %r9

	/* store sorted group back to memory */
	movq	%rax, 0(%rsi)
	movq	%rcx, 8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8, 24(%rsi)
	movq	%r9, 32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	/* advance to next group */
	addq	$64, %rsi
	decq	%rcx
	jnz	.Lgroup_loop

.Ldone:
	/* epilogue */
	popq	%rbx
	popq	%rbp
	ret

.size	sort8, .-sort8
