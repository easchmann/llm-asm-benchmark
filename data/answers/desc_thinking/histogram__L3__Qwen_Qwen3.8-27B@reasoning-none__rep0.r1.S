	.text
	.globl histogram
	.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# arg1: n      in %rdi
# arg2: data   in %rsi
# arg3: nbins  in %rdx
# arg4: hist   in %rcx
#
# We need to:
#   1. Zero out hist[0..nbins-1]
#   2. For each i in 0..n-1: hist[data[i]]++
#
# Since nbins and n are runtime, we need loops.
# We'll use simple scalar code for correctness.
# We could optimize with AVX for the zeroing step.

histogram:
	# Save callee-saved registers we'll use
	push   %rbx
	push   %rbp
	push   %r12
	push   %r13
	push   %r14
	push   %r15

	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	mov    %rdi, %r12      # r12 = n
	mov    %rsi, %r13      # r13 = data
	mov    %rdx, %r14      # r14 = nbins
	mov    %rcx, %r15      # r15 = hist

	# Step 1: Zero out hist[0..nbins-1]
	# Use rep stosq after setting up
	mov    %r15, %rdi      # rdi = dest = hist
	mov    %r14, %rcx      # rcx = count = nbins
	mov    $0, %rax        # value to store = 0
	rep stosq

	# Step 2: For i = 0 to n-1: hist[data[i]]++
	# Simple loop
	mov    $0, %rbx        # rbx = i (index into data)
	cmp    %r12, %rbx
	jae    .Ldone

.Lloop:
	mov    (%r13, %rbx, 8), %rax   # rax = data[i]
	incq   (%r15, %rax, 8)         # hist[data[i]]++
	add    $1, %rbx
	cmp    %r12, %rbx
	jl     .Lloop

.Ldone:
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbp
	pop    %rbx
	ret

	.size histogram, .-histogram
