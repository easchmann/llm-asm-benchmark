	.globl histogram
	.text

histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rcx, %r12      # r12 = hist
	movq    %rdx, %r13      # r13 = nbins

	# --- Phase 1: zero hist[0 .. nbins-1] ---
	movq    %r13, %r14
	leaq    (%r12), %r15

.Lzero:
	testq   %r14, %r14
	jle     .Lcount
	movq    $0, (%r15)
	addq    $8, %r15
	decq    %r14
	jmp     .Lzero

	# --- Phase 2: for i in 0..n-1: hist[data[i]]++ ---
.Lcount:
	movq    %rdi, %r14      # r14 = n
	movq    %rsi, %r15      # r15 = data pointer

.Lcount_loop:
	testq   %r14, %r14
	jle     .Ldone
	movq    (%r15), %rax    # rax = data[i]
	addq    $8, %r15
	decq    %r14
	incq    (%r12, %rax, 8) # hist[data[i]]++
	jmp     .Lcount_loop

.Ldone:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	ret
