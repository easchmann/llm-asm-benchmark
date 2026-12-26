# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU assembler, AT&T syntax, x86-64 System V
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each query t in [0,q):
#   idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
#
# Implemented with an classic lower-bound binary search per query:
#   invariant: all elements at indices < lo are < key,
#              all elements at indices >= lo + len are >= key.
# Terminates with len == 0, answer is lo.

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	push	%r12			# callee-saved scratch register

	# Register usage:
	#   rdi = n (per-query initial length)
	#   rsi = sorted array base
	#   rdx = remaining query count
	#   rcx = current key pointer (keys + t)
	#   r8  = current output pointer (idx + t)
	#   r9  = lo   (current lower-bound candidate)
	#   r10 = key  (keys[t])
	#   rax = len  (remaining search-space size)
	#   r11 = half (len >> 1)
	#   r12 = mid  (lo + half)

	test	%rdx, %rdx
	je	.Ldone

.Lquery_loop:
	mov	(%rcx), %r10		# key = keys[t]
	add	$8, %rcx
	xor	%r9d, %r9d		# lo = 0
	mov	%rdi, %rax		# len = n

.Lsearch:
	test	%rax, %rax
	je	.Lstore			# len == 0 -> answer is lo

	mov	%rax, %r11
	shr	$1, %r11		# half = len >> 1
	lea	(%r9,%r11), %r12	# mid = lo + half
	cmp	%r10, (%rsi,%r12,8)	# compare sorted[mid] with key
	jge	.Lupper			# sorted[mid] >= key -> go left

	# sorted[mid] < key: lo = mid + 1, len = len - half - 1
	lea	1(%r12), %r9
	sub	%r11, %rax
	sub	$1, %rax
	jmp	.Lsearch

.Lupper:
	# sorted[mid] >= key: len = half
	mov	%r11, %rax
	jmp	.Lsearch

.Lstore:
	mov	%r9, (%r8)		# idx[t] = lo
	add	$8, %r8
	dec	%rdx
	jne	.Lquery_loop

.Ldone:
	pop	%r12
	ret
	.size	lower_bound, .-lower_bound
