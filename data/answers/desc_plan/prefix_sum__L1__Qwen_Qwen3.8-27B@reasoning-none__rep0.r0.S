	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n
	# rsi = a
	# rdx = out

	# Initialize
	movq	$0, %r11        # s = 0
	movq	%rsi, %r9       # r9 = pointer to a
	movq	%rdx, %r10      # r10 = pointer to out
	movq	%rdi, %rcx      # rcx = n

	# Check if we can enter the unrolled loop (n >= 2)
	cmpq	$2, %rcx
	jb	.Lremainder       # if n < 2, jump to remainder

.Lmain_loop:
	# Process 2 elements at a time
	# First element
	movq	(%r9), %rax     # rax = a[i]
	addq	%r11, %rax      # rax = s + a[i]
	movq	%rax, (%r10)   # out[i] = rax
	addq	%rax, %r11      # s = rax  (WAIT: s was r11, now s = s + a[i] = rax)
	# Correction: The plan said:
	# tmp = *%r9
	# %r11 += tmp
	# *%r10 = %r11
	# Let's re-trace carefully.
	# Initial s is in r11.
	# We want new_s = s + a[i].
	# out[i] = new_s.
	# s = new_s.
	
	# My previous code:
	# movq (%r9), %rax  -> rax = a[i]
	# addq %r11, %rax   -> rax = a[i] + s  (correct new_s)
	# movq %rax, (%r10) -> out[i] = new_s  (correct)
	# addq %rax, %r11   -> r11 = s + new_s = s + (s + a[i]) ??? WRONG.
	# We need r11 = new_s.
	# So we should just move rax to r11, or add a[i] to r11.
	
	# Let's restart the instruction sequence for one element:
	# load a[i]
	# add to s
	# store s
	# s is updated
	
	# Let's fix the main loop body.
	
	# --- Corrected Main Loop Body (2 unroll) ---
	
	# First element of the pair
	movq	(%r9), %rax     # rax = a[i]
	addq	%r11, %rax      # rax = s + a[i]  (this is the new s)
	movq	%rax, (%r10)   # out[i] = new s
	movq	%rax, %r11      # update s to new s
	addq	$8, %r9         # next a
	addq	$8, %r10        # next out

	# Second element of the pair
	movq	(%r9), %rax     # rax = a[i+1]
	addq	%r11, %rax      # rax = s + a[i+1] (new s again)
	movq	%rax, (%r10)   # out[i+1] = new s
	movq	%rax, %r11      # update s
	addq	$8, %r9         # next a
	addq	$8, %r10        # next out

	subq	$2, %rcx        # n -= 2
	cmpq	$2, %rcx
	jge	.Lmain_loop       # if n >= 2, continue

.Lremainder:
	# Handle remaining 0 or 1 elements
	cmpq	$1, %rcx
	jl	.Ldone             # if n < 1 (i.e., 0), done
	je	.Ldone             # if n == 0, done (cmp $1, n; jl means n<1, je means n==1? No)
	
	# Let's just use a simple loop for remainder
.Lrem_loop:
	cmpq	$0, %rcx
	je	.Ldone
	movq	(%r9), %rax
	addq	%r11, %rax
	movq	%rax, (%r10)
	movq	%rax, %r11
	addq	$8, %r9
	addq	$8, %r10
	decq	%rcx
	jmp	.Lrem_loop

.Ldone:
	ret

	.size prefix_sum, .-prefix_sum
