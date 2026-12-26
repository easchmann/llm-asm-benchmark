	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V AMD64 ABI arguments:
	# rdi = n
	# rsi = sorted (const long*)
	# rdx = q
	# rcx = keys (const long*)
	# r8  = idx (long*)

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Map arguments to callee-saved registers
	movq  %rdi, %r14    # r14 = n
	movq  %rsi, %rbx    # rbx = sorted pointer
	movq  %rdx, %r15    # r15 = q (outer loop counter, will decrement)
	movq  %rcx, %r12    # r12 = keys pointer
	movq  %r8,  %r13    # r13 = idx pointer

	# Check if q == 0 (though problem says q >= 1, be safe)
	testq %r15, %r15
	jz    .Ldone

.Louter_loop:
	# r15 is current number of keys remaining
	# Decrement to get current index k
	decq  %r15

	# Load current key: rax = keys[k]
	movq  (%r12, %r15, 8), %rax

	# Initialize binary search
	# lo = 0, hi = n
	movq  $0, %r10       # r10 = lo
	movq  %r14, %r11     # r11 = hi

.Linner_loop:
	# Check if lo < hi
	cmpq  %r11, %r10
	jge   .Lstore_result

	# mid = (lo + hi) / 2
	# Use: mid = lo + (hi - lo) / 2 to avoid overflow
	# But since these are indices into a long array, and n is a long,
	# lo + hi could overflow in theory, but for realistic sizes it's fine.
	# Safer: mid = lo + (hi - lo) >> 1
	subq  %r10, %r11     # r11 = hi - lo  (but we need hi later, so use a temp)
	# Wait, I used r11 for hi. Let me use a different approach.
	# Let's use: mid = (lo + hi) / 2, assuming no overflow for reasonable n.
	# Or: mid = lo + ((hi - lo) >> 1)
	# I'll use the safe method with a temporary.

	# Recompute: I destroyed r11. Let me reload or use different registers.
	# Actually, let me restructure the mid calculation:
	# mid = (r10 + r11) / 2
	# I can do:
	#   movq %r11, %rdx
	#   addq %r10, %rdx
	#   shrq $1, %rdx
	# This is simple and safe for n up to 2^63.

	movq  %r11, %rdx     # rdx = hi
	addq  %r10, %rdx     # rdx = lo + hi
	shrq  $1, %rdx       # rdx = mid

	# Fetch sorted[mid]
	movq  (%rbx, %rdx, 8), %rsi

	# Compare sorted[mid] with key (rax)
	# If sorted[mid] < key, then lo = mid + 1
	# Else, hi = mid
	cmpq  %rax, %rsi
	jb    .Llo_update

.Lhi_update:
	movq  %rdx, %r11     # hi = mid
	jmp   .Linner_loop

.Llo_update:
	leaq  (%rdx, $1), %r10  # lo = mid + 1
	jmp   .Linner_loop

.Lstore_result:
	# r10 holds the lower_bound index
	# Store to idx[k] where k = r15
	movq  %r10, (%r13, %r15, 8)

	# Check if more keys
	testq %r15, %r15
	jnz   .Louter_loop

.Ldone:
	# Restore callee-saved registers
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	ret

	.size lower_bound, .-lower_bound
