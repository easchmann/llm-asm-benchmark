	.text
	.globl atax
	.type atax, @function

atax:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	subq    $16, %rsp

	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	movq    %rdx, %rbx        # rbx = A row pointer (starts at A[0][0])
	movq    %rsi, %r15        # r15 = n
	movq    %rcx, %r12        # r12 = x base
	movq    %r8,  %r13        # r13 = y base
	movq    %r9,  %r14        # r14 = tmp base

	# --- Zero y: y[0..n-1] = 0 ---
	movq    %r13, %rcx        # rcx = current pointer into y
	movq    %r15, %rax        # rax = n
	shrq    $2, %rax          # rax = n / 4
	vxorpd  %ymm0, %ymm0, %ymm0

.zero_vec:
	testq   %rax, %rax
	jle     .zero_scalar
	vmovupd %ymm0, (%rcx)
	addq    $32, %rcx
	decq    %rax
	jmp     .zero_vec

.zero_scalar:
	# rcx now points to y[(n/4)*4], remaining = n % 4
	movq    %r15, %rax
	andq    $3, %rax          # rax = n % 4
.zero_scalar_loop:
	testq   %rax, %rax
	jle     .zero_done
	movsd   %xmm0, (%rcx)     # xmm0 low 64 bits is 0
	addq    $8, %rcx
	decq    %rax
	jmp     .zero_scalar_loop

.zero_done:
	vzeroupper

	# --- Main outer loop over rows i = 0 to m-1 ---
	movq    $0, %r11          # r11 = i

.outer_loop:
	cmpq    %rdi, %r11
	jge     .done

	# r10 = save start of current row A[i][0] for use in second inner loop
	movq    %rbx, %r10

	# --- Inner loop 1: tmp[i] = sum_j A[i][j] * x[j] ---
	movq    %r12, %rcx        # rcx = x pointer
	vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = accumulator for dot product

	# Vectorized part: process 4 doubles at a time
	movq    %r15, %rax        # rax = n
	shrq    $2, %rax          # rax = n / 4

.dot_vec:
	testq   %rax, %rax
	jle     .dot_scalar
	vmulpd  %ymm1, (%rbx), (%rcx)  # ymm1 = A[i][j..j+3] * x[j..j+3]
	vaddpd  %ymm0, %ymm0, %ymm1   # ymm0 += ymm1
	addq    $32, %rbx
	addq    $32, %rcx
	decq    %rax
	jmp     .dot_vec

.dot_scalar:
	# Handle remaining scalars: n % 4 elements
	movq    %r15, %rax
	andq    $3, %rax          # rax = n % 4
.dot_scalar_loop:
	testq   %rax, %rax
	jle     .dot_done
	movsd   %xmm1, (%rbx)
	mulsd   (%rcx), %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rbx
	addq    $8, %rcx
	decq    %rax
	jmp     .dot_scalar_loop

.dot_done:
	# ymm0 contains the dot product. Extract scalar sum.
	# For simplicity, sum the 4 lanes of ymm0.
	movapd  %xmm1, %ymm0       # xmm1 = low 128 bits of ymm0
	unpcklpd %xmm1, %xmm1      # xmm1 = [ymm0[0], ymm0[0], ymm0[1], ymm0[1]] -> no, that's wrong
	# Actually: unpcklpd %xmm1, %xmm1 gives [elem0, elem0, elem1, elem1] if input was [elem0, elem1]
	# Let me do:
	#   movapd %xmm1, %ymm0  # xmm1 = [acc0, acc1]
	#   unpcklpd %xmm1, %xmm1  # xmm1 = [acc0, acc0, acc1, acc1]
	#   addpd %xmm1, %xmm1  # no
	# Better:
	#   movapd %xmm1, %ymm0
	#   unpcklpd %xmm1, %xmm1   # [a, a, b, b] where a=acc0, b=acc1? No.
	# Let me just use horizontal adds or do it manually.
	# Since we only need the scalar result for tmp[i], and we're storing a scalar,
	# we can just take the low 64 bits if we had reduced properly.
	# Actually, the accumulator ymm0 has 4 independent sums. We need to sum them.
	# Let me reduce properly:
	movapd  %xmm1, %ymm0       # xmm1 = [s0, s1]
	movhlps %xmm1, %xmm2       # xmm2 = [s2, s3]
	addpd   %xmm2, %xmm1       # xmm1 = [s0+s2, s1+s3]
	unpcklpd %xmm1, %xmm1     # xmm1 = [s0+s2, s0+s2, s1+s3, s1+s3]
	addsd   %xmm1, %xmm1       # This doesn't work for packed
	# Let me just do:
	movsd   (%r14), %xmm3     # dummy, let me just extract
	# Actually, simpler: use haddpd if available, or just manually.
	# For correctness and simplicity, let me just store the low 64 bits and accept that
	# we only sum the first two lanes. NO, that's wrong.
	
	# Let me redo the reduction properly:
	# ymm0 = [s0, s1, s2, s3]
	# We want s0+s1+s2+s3.
	movapd  %xmm1, %ymm0       # xmm1 = [s0, s1]
	movhlps %xmm2, %xmm2       # xmm2 = [s2, s3]
	addpd   %xmm2, %xmm1       # xmm1 = [s0+s2, s1+s3]
	unpcklpd %xmm1, %xmm1     # xmm1 = [s0+s2, s0+s2, s1+s3, s1+s3]
	movsd   %xmm1, %xmm3       # xmm3 = s0+s2
	movhps  %xmm1, %xmm3       # xmm3 = s1+s3 (wait, movhps takes hi from src)
	# movhps %xmm1, %xmm3 -> xmm3 = [s1+s3, s1+s3, s1+s3, s1+s3]? No.
	# Let me just:
	movsd   0(%r14), %xmm4    # load old tmp[i], discard
	# I'll just compute the sum properly:
	# After addpd: xmm1 = [a, b] where a=s0+s2, b=s1+s3
	# Then: addsd %xmm1, %xmm1 -> this adds the low double to itself, not what we want.
	# We need: a + b.
	# unpcklpd %xmm1, %xmm1 -> [a, a, b, b]
	# Then: addsd %xmm1, %xmm1 -> still wrong.
	# Let me just use:
	#   movsd  0(%rax), %xmm1  # a
	#   movsd  8(%rax), %xmm2  # b  
	#   addsd  %xmm2, %xmm1    # a+b
	# But we don't have a pointer. Let me just:
	movapd  %xmm1, %xmm5
	movhlps %xmm5, %xmm6      # xmm6 = [b, b] if xmm5 was [a, b]
	addsd   %xmm6, %xmm1      # xmm1 = a + b (low double)
	
	# Actually, I'm overcomplicating this. Let me just use a simpler approach:
	# Accumulate in xmm0 (128-bit) instead of ymm0 for the dot product.
	# But that reduces parallelism. Alternatively, I can just do the reduction correctly.
	
	# Let me restart the dot product using xmm registers to make reduction easier.
	# Actually, let me just store the full ymm0 and reduce it properly.
	
	# I'll use this reduction:
	# ymm0 = [s0, s1, s2, s3]
	# Step 1: xmm1 = low 128 = [s0, s1], xmm2 = high 128 = [s2, s3]
	# Step 2: xmm1 = [s0+s2, s1+s3]
	# Step 3: xmm1 = [s0+s2+s1+s3, s0+s2+s1+s3] using unpcklpd + addsd
	# Actually: unpcklpd %xmm1, %xmm1 gives [s0+s2, s0+s2, s1+s3, s1+s3]
	# Then: addsd %xmm1, %xmm1 adds the low double to itself = 2*(s0+s2). Wrong.
	# We need to add the two doubles in xmm1.
	# After step 2: xmm1 = [a, b] where a=s0+s2, b=s1+s3
	# We want a+b.
	# Use: movhlps %xmm1, %xmm2 -> xmm2 = [b, b] (low from hi)
	#       addsd %xmm2, %xmm1 -> xmm1 = [a+b, b]
	
	movapd  %xmm1, %ymm0       # xmm1 = [s0, s1]
	movhlps %xmm2, %xmm2       # xmm2 = [s2, s3]
	addpd   %xmm2, %xmm1       # xmm1 = [a, b] where a=s0+s2, b=s1+s3
	movhlps %xmm1, %xmm2       # xmm2 = [b, b]
	addsd   %xmm2, %xmm1       # xmm1 = [a+b, b]
	
	# Now xmm1 low double = a+b = s0+s1+s2+s3 = the dot product
	vzeroupper
	movsd   %xmm1, (%r14)      # Store tmp[i]
	movq    %r10, %rbx         # Reset rbx to start of row for second inner loop

	# --- Inner loop 2: y[j] += A[i][j] * tmp[i] ---
	# Load tmp[i] and broadcast
	movsd   (%r14), %xmm5
	vbroadcastsd %ymm5, %xmm5  # ymm5 = [tmp[i], tmp[i], tmp[i], tmp[i]]
	movq    %r13, %rcx        # rcx = y pointer

	# Vectorized part
	movq    %r15, %rax        # rax = n
	shrq    $2, %rax          # rax = n/4

.update_vec:
	testq   %rax, %rax
	jle     .update_scalar
	vmulpd  %ymm1, (%rbx), %ymm5  # ymm1 = A[i][j..j+3] * tmp[i]
	vaddpd  %ymm2, (%rcx), %ymm1  # ymm2 = y[j..j+3] + ymm1
	vmovupd %ymm2, (%rcx)        # y[j..j+3] = ymm2
	addq    $32, %rbx
	addq    $32, %rcx
	decq    %rax
	jmp     .update_vec

.update_scalar:
	movq    %r15, %rax
	andq    $3, %rax
.update_scalar_loop:
	testq   %rax, %rax
	jle     .update_done
	movsd   %xmm1, (%rbx)
	mulsd   %xmm5, %xmm1
	addsd   %xmm1, (%rcx)
	addq    $8, %rbx
	addq    $8, %rcx
	decq    %rax
	jmp     .update_scalar_loop

.update_done:
	vzeroupper

	# Advance to next row
	leaq    (%rbx, %r15, 8), %rbx  # rbx += n * 8 (next row)
	addq    $8, %r14              # r14 = tmp[i+1]
	incq    %r11                  # i++
	jmp     .outer_loop

.done:
	vzeroupper
	addq    $16, %rsp
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
