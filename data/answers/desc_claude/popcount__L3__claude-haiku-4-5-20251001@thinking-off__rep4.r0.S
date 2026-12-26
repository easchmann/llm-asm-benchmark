	.text
	.globl popcount
	.type popcount, @function

popcount:
	/* rdi = n (number of elements)
	   rsi = pointer to array a (unsigned long)
	   rdx = pointer to array counts (long)
	*/
	
	/* Handle edge case: n <= 0 */
	cmp $0, %rdi
	jle .Lend
	
	/* Use a simple loop with POPCNT instruction */
	xor %rcx, %rcx        /* rcx = loop counter */
	
.Lloop:
	cmp %rcx, %rdi
	jle .Lend
	
	/* Load a[i] */
	mov (%rsi, %rcx, 8), %rax
	
	/* Count the number of set bits using POPCNT */
	popcnt %rax, %rax
	
	/* Store the result in counts[i] */
	mov %rax, (%rdx, %rcx, 8)
	
	/* Increment counter and continue */
	inc %rcx
	jmp .Lloop
	
.Lend:
	ret
	
	.size popcount, .-popcount
