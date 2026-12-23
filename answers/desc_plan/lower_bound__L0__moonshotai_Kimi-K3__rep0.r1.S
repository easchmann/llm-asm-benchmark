	.file	"lower_bound.S"
	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n /* rdi */, const long *sorted /* rsi */,
#                  long q /* rdx */, const long *keys /* rcx */,
#                  long *idx /* r8 */)
#
# Straight scalar implementation: one branch-free (cmov) binary search
# per key.  Uses no vector instructions at all, so it runs correctly on
# any x86-64 CPU and cannot suffer gather/emulation pathologies.
#
# Register use:
#   r9  = t (key index)
#   rax = key
#   r10 = lo
#   r11 = hi
#   rbx = mid        (callee-saved, pushed/popped)
#   rbp = mid + 1    (callee-saved, pushed/popped)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx (unchanged)

lower_bound:
	push	%rbp
	push	%rbx
	xor	%r9d, %r9d			# t = 0

.Louter:
	cmp	%rdx, %r9			# t - q
	jge	.Ldone				# t >= q -> finished

	mov	(%rcx,%r9,8), %rax		# key = keys[t]
	xor	%r10d, %r10d			# lo = 0
	mov	%rdi, %r11			# hi = n

.Linner:
	cmp	%r11, %r10			# lo - hi
	jge	.Lstore				# lo >= hi -> converged
	mov	%r11, %rbx
	sub	%r10, %rbx			# hi - lo        (>= 0)
	shr	$1, %rbx			# (hi - lo) / 2
	add	%r10, %rbx			# rbx = mid
	cmp	%rax, (%rsi,%rbx,8)		# sorted[mid] - key (signed)
	lea	1(%rbx), %rbp			# rbp = mid + 1 (no flag clobber)
	cmovl	%rbp, %r10			# sorted[mid] <  key -> lo = mid+1
	cmovge	%rbx, %r11			# sorted[mid] >= key -> hi = mid
	jmp	.Linner

.Lstore:
	mov	%r10, (%r8,%r9,8)		# idx[t] = lo
	inc	%r9
	jmp	.Louter

.Ldone:
	pop	%rbx
	pop	%rbp
	ret
	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
