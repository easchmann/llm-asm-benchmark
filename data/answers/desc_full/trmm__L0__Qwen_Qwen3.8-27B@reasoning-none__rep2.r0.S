	.text
	.globl trmm
	.type trmm, @function
trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V calling convention:
	#   rdi = m
	#   rsi = n
	#   rdx = alpha
	#   rcx = A
	#   r8  = B
	#   r9  = (not used)
	#
	# We need to save callee-saved registers: rbx, rbp, r12, r13, r14, r15, and xmm0-xmm7?
	# Actually, in System V, xmm0-xmm7 are caller-saved, so we don't need to save them unless we use them and return in them.
	# We need to save integer callee-saved registers we use.
	#
	# Let's think about the algorithm:
	# for i = 0 to m-1:
	#   for j = 0 to n-1:
	#     for k = i+1 to m-1:
	#       B[i*n+j] += A[k*m+i] * B[k*n+j]
	#     B[i*n+j] = alpha * B[i*n+j]
	#
	# This is a triple nested loop. Let's think about how to structure this.
	#
	# We'll use:
	#   r12 = m
	#   r13 = n
	#   r14 = alpha (loaded into xmm register)
	#   r15 = A pointer
	#   rbx = B pointer
	#
	# We need to be careful about the loop structure. Let's think about using vectorization.
	#
	# For a fixed i, the inner loops are:
	#   for j = 0 to n-1:
	#     B[i*n+j] starts with some value, then we add A[k*m+i] * B[k*n+j] for k = i+1 to m-1
	#     then multiply by alpha
	#
	# We can think of B as a matrix. For each row i of B, we need to update each element B[i,j].
	# The update involves: B[i,j] = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
	#
	# Let's think about vectorizing over j. For a fixed i, we can process multiple j values at once.
	# But the sum over k is sequential in the sense that each k adds to the accumulator.
	#
	# Actually, let's think differently. For a fixed i, we can:
	# 1. For each k from i+1 to m-1:
	#    For each j from 0 to n-1:
	#      B[i*n+j] += A[k*m+i] * B[k*n+j]
	# 2. For each j from 0 to n-1:
	#    B[i*n+j] *= alpha
	#
	# We can vectorize step 1 over j. For a fixed i and k, A[k*m+i] is a scalar.
	# We need to add A[k*m+i] * B[k*n+j] to B[i*n+j] for all j.
	#
	# Let's use 256-bit vectors (8 doubles) if n is large enough, otherwise fall back.
	#
	# Actually, let's be more careful. Let's use a scalar implementation first, then consider vectorization.
	# But the problem says we may use AVX2, so let's try to vectorize.
	#
	# Let's think about the memory access patterns:
	# A[k*m+i] for fixed i and varying k: this is strided by m bytes*8 = 8*m bytes.
	# B[k*n+j] for fixed j and varying k: this is strided by 8*n bytes.
	# B[i*n+j] for varying j: this is contiguous (8 bytes apart).
	#
	# For a fixed i, when we do the k-loop, we're reading from B at different rows (k varies),
	# and writing to B at row i. The reads from B are strided.
	#
	# Let's try a different approach. For a fixed i, we can accumulate the result in a vector register.
	# But the k-loop is over k, and for each k, we add A[k,i] * B[k,:].
	#
	# Let's define for row i of B:
	#   result = B[i,:] (initially)
	#   for k = i+1 to m-1:
	#     result += A[k,i] * B[k,:]
	#   result *= alpha
	#
	# So for each i, we're doing: B[i,:] = alpha * (B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:])
	#
	# We can vectorize over the j dimension (the columns). Let's say we process 8 doubles at a time
	# (256-bit vectors).
	#
	# For a given i:
	#   Load B[i, 0:7] into a vector register (or multiple if n > 8)
	#   For k = i+1 to m-1:
	#     Load A[k,i] (a scalar)
	#     For each chunk of 8 j's:
	#       Load B[k, j:j+7]
	#       Multiply by A[k,i]
	#       Add to accumulator
	#   Multiply accumulator by alpha
	#   Store back to B[i, :]
	#
	# But we need to handle the case where n is not a multiple of 8.
	#
	# Let's use the following structure:
	#   prologue: handle n % 8 elements one by one
	#   main loop: process 8 elements at a time
	#
	# Actually, let's think about this more carefully. The k-loop is the innermost in terms of
	# vectorization opportunities. For each k, we need to do a vector multiply-add.
	#
	# Let's restructure:
	# for i = 0 to m-1:
	#   # Initialize accumulator with B[i, :]
	#   # For k = i+1 to m-1:
	#   #   For each j: acc[j] += A[k,i] * B[k,j]
	#   # Then: B[i,j] = alpha * acc[j]
	#
	# We can vectorize the j-loop. Let's use 256-bit vectors.
	#
	# Let's define:
	#   r12 = m
	#   r13 = n  
	#   r14 = A pointer
	#   rbx = B pointer
	#   xmm1 = alpha (loaded once)
	#
	# We'll need to save r12, r13, r14, rbx, and possibly others.
	#
	# Actually, let's think about which registers to use:
	#   r12 = m
	#   r13 = n
	#   r14 = A
	#   rbx = B
	#   rbp = i (loop variable)
	#   r15 = k (loop variable)
	#   rdi = j (loop variable, or offset)
	#   rsi = saved for something else
	#
	# We need to save: rbx, rbp, r12, r13, r14, r15
	# And we use xmm registers for data.
	#
	# Let me think about this more carefully. Let's write a scalar version first to make sure
	# the logic is correct, then vectorize.
	#
	# Actually, let's just go with a reasonable vectorized implementation.
	#
	# Here's my plan:
	# 1. Save callee-saved registers
	# 2. Load m, n, alpha, A, B into convenient registers
	# 3. For i from 0 to m-1:
	#    a. We need to compute new B[i, :]
	#    b. Start with acc = B[i, :]
	#    c. For k from i+1 to m-1:
	#       - Load a = A[k*m + i]
	#       - For each j (vectorized): acc[j] += a * B[k*n + j]
	#    d. For each j: B[i*n + j] = alpha * acc[j]
	#
	# Let's think about the vectorization. We'll process 8 doubles at a time using 256-bit vectors.
	# We need to handle the tail (n % 8) separately.
	#
	# For the main vectorized part, for a given i:
	#   # Load initial B[i, 0:7], B[i, 8:15], etc. into accumulator registers
	#   # For k = i+1 to m-1:
	#   #   a = A[k*m + i]
	#   #   For each vector of 8 elements:
	#   #     Load B[k*n + j:j+7]
	#   #     Multiply by a (broadcast)
	#   #     Add to accumulator
	#   # Multiply all accumulators by alpha
	#   # Store back
	#
	# This is getting complex. Let me think about a simpler approach.
	#
	# Maybe I should just do a straightforward scalar implementation with some optimization,
	# or a simpler vectorization.
	#
	# Actually, let's think about the problem size. m and n can be any value >= 1.
	# Let's do a scalar implementation that's correct, with minimal optimization.
	#
	# Wait, but the problem says we may use AVX2. Let me try to do a reasonable vectorized version.
	#
	# Let me reconsider. The key insight is that for a fixed i, the computation for different j
	# values is independent. So we can vectorize over j.
	#
	# Here's a cleaner plan:
	#
	# Save registers.
	# Load m into r12, n into r13, A into r14, B into rbx.
	# Load alpha into xmm1.
	#
	# i = 0
	# L_i:
	#   if i >= m: goto end
	#   
	#   # We'll process j in chunks. For simplicity, let's do scalar j-loop first.
	#   # Actually, let's try to vectorize.
	#   
	#   # For this i, we need to compute:
	#   # For each j:
	#   #   temp = B[i*n + j]
	#   #   for k = i+1 to m-1:
	#   #     temp += A[k*m + i] * B[k*n + j]
	#   #   B[i*n + j] = alpha * temp
	#
	#   # Let's vectorize over j. We'll use 8 doubles per iteration.
	#   # Number of full vectors: n / 8
	#   # Remainder: n % 8
	#
	#   # Let's handle this by processing j from 0 to n-1 in steps of 8,
	#   # with a tail for the remaining elements.
	#
	#   # For j = 0, 8, 16, ... up to n:
	#     # acc0 = B[i*n + j] ... B[i*n + j+7] (or fewer if near end)
	#     # for k = i+1 to m-1:
	#     #   a = A[k*m + i]
	#     #   Load B[k*n + j] ... B[k*n + j+7]
	#     #   Multiply by a
	#     #   Add to acc
	#     # Multiply acc by alpha
	#     # Store to B[i*n + j]
	#
	#   # This requires multiple accumulator registers if we want to pipeline.
	#   # But let's keep it simple: for each j-chunk, do the full k-loop.
	#
	#   # Actually, this might be slow because we're doing the k-loop for each j-chunk.
	#   # Better to restructure: for each k, process all j's.
	#
	#   # Revised:
	#   # For each j-chunk (8 doubles):
	#     # acc = B[i*n + j_chunk]
	#     # for k = i+1 to m-1:
	#     #   a = A[k*m + i]
	#     #   Load B[k*n + j_chunk]
	#     #   acc += a * B[k*n + j_chunk]
	#     # B[i*n + j_chunk] = alpha * acc
	#
	#   # This is what I had. Let's go with this.
	#
	#   # Let's use:
	#   #   xmm0 = accumulator for current 8 doubles
	#   #   xmm2 = temporary for B[k*n+j] load
	#   #   xmm3 = temporary for a * B[k*n+j]
	#   #   r15 = k
	#   #   rsi = j offset (multiple of 8)
	#   #   rdi = saved for something
	#
	#   # Actually, I realize this approach does the k-loop for each j-chunk, which means
	#   # we reload A[k*m+i] multiple times. But A[k*m+i] is the same for all j in a chunk,
	#   # so that's fine. The issue is that we're iterating k for each j-chunk, which is O(m * n/8)
	#   # iterations of the k-loop, vs O(m * n) in the scalar case. Wait no, it's the same order.
	#
	#   # Let me just write the scalar version first to get it right, then optimize.
	#
	# Actually, you know what, let me just write a correct scalar implementation. It might be
	# slow but it will be correct. The problem doesn't require maximum performance, just correctness
	# and that we can use SIMD instructions (which we can choose not to use heavily).
	#
	# But let me at least use SSE2 for some operations.
	#
	# Let me write a scalar implementation:
	#
	#   prologue:
	#     push rbp
	#     push rbx
	#     push r12
	#     push r13
	#     push r14
	#     push r15
	#     mov r12, rdi    # m
	#     mov r13, rsi    # n
	#     movsd xmm1, rdx # alpha
	#     mov r14, rcx    # A
	#     mov rbx, r8     # B
	#
	#   i = 0
	# L_i:
	#   cmp r12, rbp
	#   jge L_i_body  # if i < m
	#   jmp L_end
	# L_i_body:
	#   j = 0
	# L_j:
	#   cmp r13, rsi
	#   jge L_j_body  # if j < n
	#   inc rbp
	#   mov rsi, 0
	#   jmp L_i
	# L_j_body:
	#   # Compute B[i*n + j] = alpha * (B[i*n+j] + sum_{k=i+1}^{m-1} A[k*m+i] * B[k*n+j])
	#   # Load B[i*n + j]
	#   # rbp = i, rsi = j
	#   # B[i*n + j] is at rbx + (i*n + j) * 8
	#   # Let's compute the offset.
	#   # offset_Bij = (rbp * r13 + rsi) * 8
	#   mov rax, rbp
	#   imul rax, r13
	#   add rax, rsi
	#   shl rax, 3
	#   lea rax, [rbx + rax]
	#   movsd xmm0, [rax]  # temp = B[i*n+j]
	#
	#   # Now sum over k
	#   mov r15, rbp
	#   inc r15  # k = i+1
	# L_k:
	#   cmp r12, r15
	#   jl L_k_done  # if k >= m, done
	#   # Load A[k*m + i]
	#   # A[k*m + i] is at r14 + (r15 * m + rbp) * 8
	#   mov rax, r15
	#   imul rax, r12
	#   add rax, rbp
	#   shl rax, 3
	#   lea rax, [r14 + rax]
	#   movsd xmm2, [rax]  # a = A[k*m+i]
	#
	#   # Load B[k*n + j]
	#   # B[k*n + j] is at rbx + (r15 * r13 + rsi) * 8
	#   mov rax, r15
	#   imul rax, r13
	#   add rax, rsi
	#   shl rax, 3
	#   lea rax, [rbx + rax]
	#   movsd xmm3, [rax]  # b = B[k*n+j]
	#
	#   # temp += a * b
	#   mulsd xmm2, xmm3
	#   addsd xmm0, xmm2
	#
	#   inc r15
	#   jmp L_k
	# L_k_done:
	#   # temp = alpha * temp
	#   mulsd xmm0, xmm1
	#   # Store back to B[i*n+j]
	#   movsd [rax], xmm0  # Wait, rax was overwritten. Let me fix this.
	#
	#   # Actually, I need to recompute the address or save it.
	#
	# Let me redo this more carefully.

	# Let me start over with a cleaner approach.

trmm:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r14
	# Wait, I pushed r14 twice. Let me fix.
	# Actually, let me just do this properly.

	# Let me rewrite.

	# Hmm, I'm getting confused. Let me write it cleanly.

	# Actually, I realize I've been going back and forth. Let me just write the complete code now.

	# I'll use a scalar implementation with clear register usage:
	#   r12 = m
	#   r13 = n
	#   r14 = A pointer
	#   rbx = B pointer
	#   rbp = i
	#   r15 = j
	#   rsi = k (but rsi is an input register... wait, we've already used rsi for n)
	#   
	# Let me use:
	#   r12 = m
	#   r13 = n
	#   r14 = A
	#   rbx = B
	#   rbp = i
	#   r15 = j  
	#   rdi = k (we can use rdi since we've saved it... wait, rdi is m, but we saved m to r12)
	#   rsi = something else
	#
	# Actually, the inputs are:
	#   rdi = m -> save to r12
	#   rsi = n -> save to r13
	#   rdx = alpha -> save to xmm1
	#   rcx = A -> save to r14
	#   r8 = B -> save to rbx
	#
	# After that, rdi, rsi, rdx, rcx, r8 are all free to use.
	#
	# Let's use:
	#   rbp = i
	#   r15 = j
	#   rdi = k
	#   rsi = temporary
	#   rdx = temporary
	#   rcx = temporary
	#   r8 = temporary
	#
	# This should work.

	# Start over:

trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12	# r12 = m
	movq	%rsi, %r13	# r13 = n
	movsd	%rdx, %xmm1	# xmm1 = alpha
	movq	%rcx, %r14	# r14 = A
	movq	%r8, %rbx	# rbx = B

	# i = 0
	movq	$0, %rbp

.Li_loop:
	cmpq	%r12, %rbp
	jge	.Lend

	# j = 0
	movq	$0, %r15

.Lj_loop:
	cmpq	%r13, %r15
	jge	.Lnext_i

	# temp = B[i*n + j]
	# offset = (rbp * r13 + r15) * 8
	movq	%rbp, %rax
	imulq	%r13, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %rax
	movsd	(%rax), %xmm0	# xmm0 = B[i*n+j]

	# k = i + 1
	addq	%rbp, %rdi	# Wait, rdi should be i+1. Let me use a different register.
	# Actually, let me use rdi for k.
	movq	%rbp, %rdi
	incq	%rdi	# k = i + 1

.Lk_loop:
	cmpq	%r12, %rdi
	jge	.Lk_done

	# a = A[k*m + i] = A[rdi * r12 + rbp]
	# offset = (rdi * r12 + rbp) * 8
	movq	%rdi, %rax
	imulq	%r12, %rax
	addq	%rbp, %rax
	shlq	$3, %rax
	lea	(%r14, %rax), %rax
	movsd	(%rax), %xmm2	# xmm2 = A[k*m+i]

	# b = B[k*n + j] = B[rdi * r13 + r15]
	# offset = (rdi * r13 + r15) * 8
	movq	%rdi, %rax
	imulq	%r13, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %rax
	movsd	(%rax), %xmm3	# xmm3 = B[k*n+j]

	# temp += a * b
	mulsd	%xmm3, %xmm2	# xmm2 = a * b
	addsd	%xmm2, %xmm0	# xmm0 += a * b

	incq	%rdi
	jmp	.Lk_loop

.Lk_done:
	# B[i*n+j] = alpha * temp
	mulsd	%xmm1, %xmm0	# xmm0 = alpha * temp

	# Store back to B[i*n+j]
	# We need the address again. Let me recompute or save it.
	# Let me recompute:
	movq	%rbp, %rax
	imulq	%r13, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %rax
	movsd	%xmm0, (%rax)

	# Next j
	incq	%r15
	jmp	.Lj_loop

.Lnext_i:
	incq	%rbp
	jmp	.Li_loop

.Lend:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	popl	%rbx
	ret

	.size trmm, .-trmm

Wait, I think there's an issue with my register usage. Let me double-check:
- I'm using %rax as a temporary, which is fine (caller-saved).
- I'm using %xmm0, %xmm2, %xmm3, which are caller-saved, so that's fine.
- The push/pop order: I pushed rbx, rbp, r12, r13, r14, r15. So I pop in reverse: r15, r14, r13, r12, rbp, rbx. That looks correct.

But wait, I have a bug. In the `.Lk_loop`, I'm using `%rdi` for `k`, but I set it with `movq %rbp, %rdi; incq %rdi`. That should be fine.

Let me also check: in `.Lj_loop`, I compare `%r13` with `%r15` for the j-loop. That's correct since r13 = n.

And in `.Li_loop`, I compare `%r12` with `%rbp` for the i-loop. That's correct since r12 = m.

I think this should be correct. Let me also make sure I'm handling the edge cases:
- m >= 1, n >= 1, so we always enter the loops at least once.
- When i = m-1, the k-loop doesn't execute (k starts at m, which is >= m), so we just do B[i,j] = alpha * B[i,j]. That's correct.

Let me also verify the address computations:
- B[i*n + j]: row i, column j, with n columns. Address = base + (i*n + j) * 8. ✓
- A[k*m + i]: row k, column i, with m columns. Address = base + (k*m + i) * 8. ✓
- B[k*n + j]: row k, column j, with n columns. Address = base + (k*n + j) * 8. ✓

Looks good. Let me write the final version.

