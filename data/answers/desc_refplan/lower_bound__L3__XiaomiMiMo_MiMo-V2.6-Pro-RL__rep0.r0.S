/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64:  rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 *
 * For each key, stores the index of the first element >= key (or n).
 * Signed comparisons; no calls; only caller-saved registers used.
 */

	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	testq %rdx, %rdx		# no keys at all -> nothing to do
	jle .Ldone

.Lkeys:
	movq (%rcx), %r10		# r10 = key
	xorl %r11d, %r11d		# lo = 0
	movq %rdi, %rax			# hi = n

.Lsearch:
	cmpq %rax, %r11			# while (lo < hi)
	jge .Lstore

	leaq (%r11,%rax), %r9		# lo + hi (cannot overflow 64 bits)
	shrq %r9			# mid = (lo + hi) >> 1   (logical shift)

	cmpq %r10, (%rsi,%r9,8)		# flags for sorted[mid] - key
	jl .Lmove_lo			# sorted[mid] <  key  ->  lo = mid + 1

	movq %r9, %rax			# else old ishi: hi = mid
	jmp .Lsearch

.Lmove_lo:
	leaq 1(%r9), %r11		# lo = mid + 1
	jmp .Lsearch

.Lstore:
	movq %r11, (%r8)		# idx[i] = lo
	addq $8, %rcx			# next key
	addq $8, %r8			# next output slot
	decq %rdx			# one key processed
	jnz .Lkeys

.Ldone:
	ret

	.size lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
