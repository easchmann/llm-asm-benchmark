/* sort8.S - Sorting network for 8-element chunks using scalar instructions */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention */

#include <linux/asm.h>

/* Macro for compare-swap: if (lo > hi) swap(lo, hi) */
.macro SWAP lo hi
	cmp \hi, \lo          /* compute lo - hi */
	cmovg \lo, %rax       /* if lo > hi, rax = lo */
	cmovg \hi, \lo        /* if lo > hi, lo = hi */
	cmovg %rax, \hi       /* if lo > hi, hi = original lo */
.endm

.globl sort8
.type sort8, @function
sort8:
	/* Save callee-saved registers we use for data */
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rsi, %rdx        /* %rdx = current pointer into array */
	mov %rdi, %rcx        /* %rcx = n (number of elements) */
	test %rcx, %rcx
	jz 1f                 /* if n == 0, nothing to do */

2:  /* Loop over groups of 8 elements */
	/* Load 8 elements into registers r8-r15 */
	mov (%rdx), %r8
	mov 8(%rdx), %r9
	mov 16(%rdx), %r10
	mov 24(%rdx), %r11
	mov 32(%rdx), %r12
	mov 40(%rdx), %r13
	mov 48(%rdx), %r14
	mov 56(%rdx), %r15

	/* Apply the 19 compare-swap operations of the sorting network */
	SWAP %r8,  %r9    /* {0, 1} */
	SWAP %r10, %r11   /* {2, 3} */
	SWAP %r12, %r13   /* {4, 5} */
	SWAP %r14, %r15   /* {6, 7} */
	SWAP %r8,  %r10   /* {0, 2} */
	SWAP %r9,  %r11   /* {1, 3} */
	SWAP %r12, %r14   /* {4, 6} */
	SWAP %r13, %r15   /* {5, 7} */
	SWAP %r9,  %r10   /* {1, 2} */
	SWAP %r13, %r14   /* {5, 6} */
	SWAP %r8,  %r12   /* {0, 4} */
	SWAP %r11, %r15   /* {3, 7} */
	SWAP %r9,  %r13   /* {1, 5} */
	SWAP %r10, %r14   /* {2, 6} */
	SWAP %r9,  %r12   /* {1, 4} */
	SWAP %r11, %r14   /* {3, 6} */
	SWAP %r10, %r12   /* {2, 4} */
	SWAP %r11, %r13   /* {3, 5} */
	SWAP %r11, %r12   /* {3, 4} */

	/* Store the sorted 8 elements back to memory */
	mov %r8, (%rdx)
	mov %r9, 8(%rdx)
	mov %r10, 16(%rdx)
	mov %r11, 24(%rdx)
	mov %r12, 32(%rdx)
	mov %r13, 40(%rdx)
	mov %r14, 48(%rdx)
	mov %r15, 56(%rdx)

	add $64, %rdx       /* advance pointer by 8 * sizeof(long) = 64 bytes */
	sub $8, %rcx        /* decrement element count by 8 */
	jnz 2b              /* loop while rcx != 0 */

1:  /* Restore callee-saved registers and return */
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	ret

.size sort8, .-sort8
