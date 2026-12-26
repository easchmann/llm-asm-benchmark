	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V):
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	# Save callee-saved registers we'll use
	pushq   %rbx
	pushq   %r12

	# %rbx = end of sorted array (sorted + n * 8)
	# %rsi = base of sorted array
	leaq    (%rsi, %rdi, 8), %rbx

	# Quick exit if no keys
	testq   %rdx, %rdx
	je      .Lend

.Louter:
	# Load current key into %r12
	movq    (%rcx), %r12

	# Set up binary search pointers
	# %r10 = low  (points to start of search range)
	# %r11 = high (points to end of search range, exclusive)
	movq    %rsi, %r10
	movq    %rbx, %r11

.Lsearch:
	# Terminate when low == high
	cmpq    %r11, %r10
	je      .Lfound

	# Compute mid = low + (high - low) / 2 (in element units)
	# Use %r9 as a temporary register for the distance
	subq    %r10, %r9          # r9 = high - low (byte difference)
	shrq    $3, %r9            # r9 = (high - low) / 8 (element difference)
	leaq    (%r10, %r9, 8), %r9  # r9 = mid pointer

	# Load the value at mid
	movq    (%r9), %rax        # rax = sorted[mid]

	# Compare sorted[mid] with key
	# If sorted[mid] >= key, we can go left (high = mid)
	# If sorted[mid] < key, we must go right (low = mid + 1)
	cmpq    %r12, %rax
	jge     .Lgo_left

.Lgo_right:
	# low = mid + 1
	leaq    8(%r9), %r10
	jmp     .Lsearch

.Lgo_left:
	# high = mid
	movq    %r9, %r11
	jmp     .Lsearch

.Lfound:
	# At this point, %r10 == %r11, which is the lower_bound position
	# Compute index = (r10 - rsi) / 8
	subq    %rsi, %r10
	shrq    $3, %r10

	# Store the result
	movq    %r10, (%r8)

	# Advance to next key
	addq    $8, %rcx
	addq    $8, %r8
	decq    %rdx
	jnz     .Louter

.Lend:
	# Restore callee-saved registers
	popq    %r12
	popq    %rbx
	ret

	.size lower_bound, .-lower_bound
