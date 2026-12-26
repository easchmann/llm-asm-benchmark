/*
 * sort8 - Sort an array of 64-bit integers in place using a fixed 8-element sorting network.
 * The array length n is a positive multiple of 8.
 *
 * System V AMD64 calling convention:
 *   rdi = n (number of elements)
 *   rsi = a (pointer to array)
 */

.section .text
.globl sort8
.type sort8, @function

/*
 * Macro to conditionally swap two registers if the first is greater than the second.
 * Uses %rax as a temporary register.
 * Arguments: \a = first register (will hold min after swap), \b = second register (will hold max).
 */
.macro SWAP a, b
	mov \a, %rax
	cmp \b, %rax
	cmovg \b, \a
	cmovg %rax, \b
.endm

sort8:
	/* Save callee-saved registers that we use for data */
	push %r12
	push %r13
	push %r14
	push %r15

	/* rcx = number of 8-element chunks */
	mov %rdi, %rcx
	shr $3, %rcx
	test %rcx, %rcx
	jz .Ldone

.Lloop:
	/* Load 8 elements from memory into registers */
	mov (%rsi), %r8
	mov 8(%rsi), %r9
	mov 16(%rsi), %r10
	mov 24(%rsi), %r11
	mov 32(%rsi), %r12
	mov 40(%rsi), %r13
	mov 48(%rsi), %r14
	mov 56(%rsi), %r15

	/* Apply the 19 compare-swap operations of the sorting network */
	SWAP %r8, %r9   /* {0, 1} */
	SWAP %r10, %r11  /* {2, 3} */
	SWAP %r12, %r13  /* {4, 5} */
	SWAP %r14, %r15  /* {6, 7} */
	SWAP %r8, %r10   /* {0, 2} */
	SWAP %r9, %r11   /* {1, 3} */
	SWAP %r12, %r14  /* {4, 6} */
	SWAP %r13, %r15  /* {5, 7} */
	SWAP %r9, %r10   /* {1, 2} */
	SWAP %r13, %r14  /* {5, 6} */
	SWAP %r8, %r12   /* {0, 4} */
	SWAP %r11, %r15  /* {3, 7} */
	SWAP %r9, %r13   /* {1, 5} */
	SWAP %r10, %r14  /* {2, 6} */
	SWAP %r9, %r12   /* {1, 4} */
	SWAP %r11, %r14  /* {3, 6} */
	SWAP %r10, %r12  /* {2, 4} */
	SWAP %r11, %r13  /* {3, 5} */
	SWAP %r11, %r12  /* {3, 4} */

	/* Store the sorted 8 elements back to memory */
	mov %r8, (%rsi)
	mov %r9, 8(%rsi)
	mov %r10, 16(%rsi)
	mov %r11, 24(%rsi)
	mov %r12, 32(%rsi)
	mov %r13, 40(%rsi)
	mov %r14, 48(%rsi)
	mov %r15, 56(%rsi)

	/* Advance to next chunk */
	add $64, %rsi
	dec %rcx
	jnz .Lloop

.Ldone:
	/* Restore callee-saved registers */
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	ret

.size sort8, .-sort8
