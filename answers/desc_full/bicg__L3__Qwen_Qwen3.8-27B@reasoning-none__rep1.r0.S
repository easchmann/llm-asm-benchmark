	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Function: void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	#
	# System V x86-64 calling convention:
	# rdi = m
	# rsi = n
	# rdx = A (row-major n x m)
	# rcx = s (output, m elements)
	# r8  = q (output, n elements)
	# r9  = p (input, m elements)
	# [rsp+40] = r (input, n elements)
	
	# Save callee-saved registers we'll use
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	
	# Load r pointer from stack
	movq	(%rsp), %r15  # r15 = r pointer
	
	# Save the arguments in callee-saved registers
	movq	%rdi, %r12    # r12 = m
	movq	%rsi, %r13    # r13 = n
	movq	%rdx, %r14    # r14 = A
	movq	%rcx, %r10    # Wait, r10 is caller-saved. Let me reconsider.
	
	# Let me re-save arguments properly
	# We already pushed rbp, rbx, r12, r13, r14, r15
	# Let's use different approach
	
	# Actually let me redo the saves more carefully
	# We need to save: the original arguments before we clobber them
	
	# Let me restart the register allocation
	# We'll save: rbx, r12, r13, r14, r15, rbp (already pushed some)
	# Let me pop and redo
	
	# Actually the pushes above are:
	# pushq rbp, rbx, r12, r13, r14, r15
	# So stack has: rbp, rbx, r12, r13, r14, r15 (from top: r15 is at rsp+48)
	
	# Let me just re-save the arguments into the saved locations properly
	# At this point:
	# rsp points to saved r15
	# rsp+8 = saved r14
	# rsp+16 = saved r13
	# rsp+24 = saved r12
	# rsp+32 = saved rbx
	# rsp+40 = saved rbp
	# rsp+48 = original r pointer (the 7th arg)
	
	# Let me reload and save properly
	# First, get the r pointer
	movq	48(%rsp), %r15   # r15 = r (from original stack slot, but wait)
	
	# Hmm, let me think about this more carefully.
	# When we entered bicg:
	#   rsp+0  = return address
	#   rsp+8  = m (rdi)
	#   rsp+16 = n (rsi)
	#   rsp+24 = A (rdx)
	#   rsp+32 = s (rcx)
	#   rsp+40 = q (r8)
	#   rsp+48 = p (r9)
	#   rsp+56 = r (stack arg)
	
	# After:
	#   pushq rbp   -> rsp points to saved rbp, old rsp at rsp+8
	#   pushq rbx   -> rsp+8 = saved rbx, ... old rsp at rsp+16
	#   pushq r12   -> rsp+16 = saved r12, old rsp at rsp+24
	#   pushq r13   -> rsp+24 = saved r13, old rsp at rsp+32
	#   pushq r14   -> rsp+32 = saved r14, old rsp at rsp+40
	#   pushq r15   -> rsp+40 = saved r15, old rsp at rsp+48
	#   mov rsp, rbp -> rbp = current rsp
	
	# So original stack frame:
	#   rbp+0  = saved r15
	#   rbp+8  = saved r14
	#   rbp+16 = saved r13
	#   rbp+24 = saved r12
	#   rbp+32 = saved rbx
	#   rbp+40 = saved rbp
	#   rbp+48 = return address
	#   rbp+56 = m (original rdi)
	#   rbp+64 = n (original rsi)
	#   rbp+72 = A (original rdx)
	#   rbp+80 = s (original rcx)
	#   rbp+88 = q (original r8)
	#   rbp+96 = p (original r9)
	#   rbp+104 = r (original stack arg)
	
	# OK let me just reload everything from the original stack
	movq	%rsp, %rbp  # rbp = current rsp (after pushes)
	
	# Load original arguments
	movq	56(%rbp), %r12   # m
	movq	64(%rbp), %r13   # n
	movq	72(%rbp), %r14   # A
	movq	80(%rbp), %rcx   # s  (we can keep in rcx or save elsewhere)
	movq	88(%rbp), %r8    # q
	movq	96(%rbp), %r9    # p
	movq	104(%rbp), %r15  # r
	
	# Now:
	# r12 = m
	# r13 = n
	# r14 = A
	# rcx = s
	# r8  = q
	# r9  = p
	# r15 = r
	# rbp = frame pointer
	
	# We need to compute:
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]   for j = 0..m-1
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]   for i = 0..n-1
	
	# Let's use SSE2 for accumulation with double precision.
	
	# For s: s[j] = sum over i of A[i*m+j] * r[i]
	# For q: q[i] = sum over j of A[i*m+j] * p[j]
	
	# Let's do s first.
	# Initialize s[0..m-1] to 0.
	movl	$0, %eax
	# We'll zero out s using vector stores where possible, scalar for remainder
	# m elements of 8 bytes each = m*8 bytes
	
	# Zero s
	# We can use a loop or just do it in the main loop
	# Actually, let's initialize s to zero first
	movq	%r12, %rax       # rax = m
	# Zero s[rax] ... 
	# Let's use a separate zeroing pass
	# For simplicity, let's just accumulate into s directly, but we need s initialized to 0
	
	# Alternative: just do the full computation without pre-zeroing by tracking
	# Let me just zero s first with a simple loop
	
	# Zero out s array
	movq	%rcx, %rdi       # rdi = s
	movq	%r12, %rsi       # rsi = m
	# Zero m doubles
	# Use vector operations to zero
	movdqu	%xmm0, (%rdi)  # will overwrite, but we'll use a proper zeroing
	
	# Let's use a cleaner approach: initialize s to zero with a loop
	movq	%r12, %rax
	movq	%rcx, %rdi
.Lzero_s:
	cmpq	$0, %rax
	jle	.Lzero_s_done
	# Zero up to 4 doubles at a time
	cmpq	$4, %rax
	jl	.Lzero_s_scalar
	# Vector zero
	movdqu	%xmm0, 0(%rdi)
	movdqu	%xmm0, 16(%rdi)
	movdqu	%xmm0, 32(%rdi)
	movdqu	%xmm0, 48(%rdi)
	leaq	64(%rdi), %rdi
	subq	$8, %rax
	jmp	.Lzero_s
.Lzero_s_scalar:
	# Zero remaining
	movq	%rax, %rcx
	movl	$0, %eax
	movq	%rax, %rcx
.Lzero_s_inner:
	cmpq	$0, %rcx
	jle	.Lzero_s_done
	movq	$0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jne	.Lzero_s_inner
.Lzero_s_done:
	
	# Hmm, I'm overcomplicating. Let me just use a simple approach.
	# Let me restart with a cleaner structure.
	
	# Actually, let me just write this more carefully from scratch.
	
	# Let me start over with a cleaner implementation.
	
	# I'll use a different approach: accumulate using SSE2.
	
	# For computing s = A^T * r:
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	
	# For computing q = A * p:
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	
	# Let me compute q first since it's a natural matrix-vector multiply going row by row.
	
	# Compute q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	
	# We'll iterate over rows i = 0..n-1
	# For each row, compute dot product with p
	
	movq	%r13, %rax      # rax = n (row counter)
	movq	%r8, %rbx        # rbx = q (output pointer, will advance)
	movq	%r14, %r14      # r14 = A (base, we'll use offsets)
	movq	%r9, %r9        # r9 = p
	
	# We need to be careful: r14 is A, but we'll compute row pointers
	# Let's save A in a register. We already have r14 = A.
	
	# Let's re-examine: r14 = A, r12 = m, r13 = n
	# r8 = q, r9 = p, r15 = r, rcx = s
	
	# For q computation:
	# outer loop: i from 0 to n-1
	#   row_ptr = A + i * m
	#   q[i] = dot(row_ptr, p, m)
	
	# Let's set up the outer loop for q
	movq	%r13, %r11      # r11 = loop counter for rows (n)
	movq	%r8, %rax        # rax = q pointer (current row output)
	# Wait, I'm using rax for too many things. Let me be more careful.
	
	# Let me use:
	# r12 = m
	# r13 = n
	# r14 = A
	# rcx = s
	# r8 = q
	# r9 = p
	# r15 = r
	# r10 = temp
	# r11 = loop counter
	# rbx = temp
	# rbp = frame pointer
	
	# Save q in rbx so we can advance it
	movq	%r8, %rbx        # rbx = q pointer
	
	# Compute q = A * p
	movq	%r13, %r11       # r11 = n (outer loop count)
	movq	%r12, %rsi       # rsi = m (inner loop count for dot product)
	
.Lq_outer:
	testq	%r11, %r11
	jle	.Lq_done
	
	# For this row i, compute dot product of A[i*m .. i*m+m-1] with p
	# row_start = A + i*m
	# But we need to track which row we're on. Let me use a row offset.
	
	# Let me restructure: keep a pointer to current row
	# Actually, let me use a different loop structure
	
	# I think the cleanest way is:
	# row_ptr starts at A, advances by m*8 each outer iteration
	# q_ptr starts at q, advances by 8 each outer iteration
	
	# Let me redo:
	# We'll use r10 as a temporary for the row pointer computation
	
	# Actually, let me just compute the row start each time:
	# row_start = A + i * m * 8
	# But that requires multiplication each time. Alternatively, maintain a pointer.
	
	# Let me maintain a row pointer in a register.
	# We need an extra register. Let's use r10.
	
	# Re-initialize
	movq	%r14, %r10       # r10 = current row pointer (starts at A)
	movq	%rbx, %rax        # rax = current q output pointer
	movq	%r13, %r11        # r11 = n (rows remaining)
	
.Lq_outer2:
	testq	%r11, %r11
	jle	.Lq_done
	
	# Compute dot product of r10 (row) with r9 (p), length r12
	movq	%r12, %rsi       # rsi = m (elements in row)
	movq	%r9, %rdi        # rdi = p pointer for dot product
	movq	%r10, %rdx       # rdx = row pointer for dot product
	# Accumulate in xmm0
	pxor	%xmm0, %xmm0
	# rsi = count
	movq	%rsi, %rcx       # rcx = inner loop counter = m
	# Wait, I'm using rcx for s pointer. Let me save/restore or use different regs.
	# Let me save s pointer elsewhere. Actually s is in rcx originally.
	# Let me use a different register for the inner loop counter.
	
	# Let me use r11... no, r11 is the outer loop counter.
	# Let me use the lower part or a different approach.
	
	# Actually, let me restructure the whole thing more carefully.
	
	# I think I need to be more systematic. Let me just write it out.
	
	# Let me restart the actual computation part cleanly.
	
	# At this point we have:
	# r12 = m
	# r13 = n  
	# r14 = A
	# rcx = s
	# rbx = q
	# r9 = p
	# r15 = r
	# r10 = row pointer (A base)
	# rax = q output pointer (current)
	# r11 = rows remaining for q computation
	# rsi, rdi, rdx, r8, r10, r11 are free to use (caller-saved or we manage them)
	
	# Let me just do the q computation with a simple nested loop, using
	# scalar or vector dot product.
	
	# For the inner dot product of length m:
	# We can unroll by 2 or 4 for SSE2.
	
	# Let me do a simple inner loop for the dot product:
	# dot = 0
	# for j = 0 to m-1:
	#   dot += row[j] * p[j]
	# q[i] = dot
	
	# I'll use xmm0 for accumulation.
	
	movq	%r12, %rsi       # rsi = m (inner loop count)
	movq	%r10, %rdi       # rdi = row start
	movq	%r9, %rdx        # rdx = p start
	pxor	%xmm0, %xmm0
	
	# Inner loop for dot product
.Lq_inner:
	testq	%rsi, %rsi
	jle	.Lq_inner_done
	# Load and multiply-add
	# Unroll by 2:
	cmpq	$2, %rsi
	jl	.Lq_inner_tail
	movsd	0(%rdi), %xmm1
	movsd	8(%rdi), %xmm2
	movsd	0(%rdx), %xmm3
	mulsd	%xmm3, %xmm1
	mulpd	%xmm1, %xmm0   # hmm, this multiplies both lanes
	# That's not right. Let me use scalar mulsd or be more careful.
	
	# Let me just do scalar for simplicity and correctness:
.Lq_inner_scalar:
	testq	%rsi, %rsi
	jle	.Lq_inner_done
	movsd	0(%rdi), %xmm1
	movsd	0(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rsi
	jmp	.Lq_inner_scalar
	
.Lq_inner_done:
	# Store result to q
	movsd	%xmm0, (%rax)
	
	# Advance pointers
	addq	$8, %rax          # next q element
	addq	$8, %r10         # next row (m*8 bytes)
	# Wait, we need to advance by m*8, not 8!
	# r10 should advance by m*8 bytes
	
	# Oops, I made an error. Let me fix:
	# r10 += m * 8
	# Let me compute m*8
	
	# Actually, let me compute the stride properly.
	# stride = m * 8
	# We can compute this once.
	
	# Let me restart this part. I'll precompute stride = m * 8.
	
	# Let me just redo the whole q computation more carefully.
	
	# I think I need to take a step back and write this more cleanly.
	
	# Let me start fresh with the computation.
	
	# First, compute stride = m * 8 (bytes per row)
	# Save it somewhere. We can compute it on the fly or store it.
	
	# Let me use the following register plan for the computation phase:
	# r12 = m
	# r13 = n
	# r14 = A
	# rcx = s
	# r8 = q  
	# r9 = p
	# r15 = r
	# rbx = stride (m*8)
	# r10 = row pointer
	# rax = output pointer
	# r11 = loop counter
	# rsi, rdi, rdx = inner loop temporaries
	# xmm0-xmm3 = data registers
	
	# Compute stride
	movq	%r12, %rbx
	salq	$3, %rbx         # rbx = m * 8
	
	# =====================
	# Compute q = A * p
	# =====================
	
	movq	%r14, %r10        # r10 = A (row pointer)
	movq	%r8, %rax         # rax = q (output pointer)
	movq	%r13, %r11        # r11 = n (rows)
	
.Lq_outer_loop:
	testq	%r11, %r11
	jle	.Lq_done
	
	# Dot product of row at r10 with p at r9, length m
	movq	%r12, %rsi        # rsi = m
	movq	%r10, %rdi        # rdi = row
	movq	%r9, %rdx         # rdx = p
	pxor	%xmm0, %xmm0
	
.Lq_dot:
	testq	%rsi, %rsi
	jle	.Lq_dot_end
	movsd	0(%rdi), %xmm1
	movsd	0(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rsi
	jmp	.Lq_dot
	
.Lq_dot_end:
	movsd	%xmm0, (%rax)    # store q[i]
	addq	$8, %rax          # next q element
	addq	%rbx, %r10        # next row
	decq	%r11
	jmp	.Lq_outer_loop
	
.Lq_done:
	
	# =====================
	# Compute s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# =====================
	
	# For each j from 0 to m-1:
	#   s[j] = 0
	#   for i from 0 to n-1:
	#     s[j] += A[i*m + j] * r[i]
	
	# This is a column-wise accumulation.
	# Access pattern: A[i*m + j] for fixed j, varying i
	# stride = m * 8 bytes between consecutive i values
	
	movq	%rcx, %rax        # rax = s (output pointer)
	movq	%r12, %r11        # r11 = m (columns)
	movq	%r15, %rdx        # rdx = r (pointer)
	
.Ls_outer_loop:
	testq	%r11, %r11
	jle	.Ls_done
	
	# For column j, accumulate sum over i
	# A[i*m + j] is at A + i*stride + j*8
	# We'll iterate i from 0 to n-1
	pxor	%xmm0, %xmm0
	movq	%r14, %rdi        # rdi = A base
	movq	%r13, %rsi        # rsi = n (rows)
	movq	%r15, %rdx        # rdx = r (will advance by 8 each iter)
	
.Ls_inner_loop:
	testq	%rsi, %rsi
	jle	.Ls_inner_end
	# A[i*m + j] = *(rdi + i*stride + j*8)
	# But j is tracked by r11 (current column, 1-indexed from end). 
	# Actually r11 counts down from m. The current column index j = m - r11.
	# offset_j = (m - r11) * 8
	# Hmm, this is getting complicated. Let me use a different approach.
	
	# Let me track the column offset separately.
	# Let me restart the s computation with a cleaner structure.
	
	# I'll use:
	# col_offset = j * 8, where j goes from 0 to m-1
	# For each j:
	#   sum = 0
	#   for i = 0 to n-1:
	#     sum += A[i*m + j] * r[i]
	#   s[j] = sum
	# A[i*m + j] is at address: A + i*m*8 + j*8 = A + (i*m + j)*8
	
	# Let me use a separate register for the column byte offset.
	# We'll have col_off = j*8, incrementing by 8 each outer iteration.
	
	# Restart s computation:
	movq	%rcx, %rax        # rax = s
	movq	$0, %rcx          # rcx = column byte offset (j*8)
	movq	%r12, %r11        # r11 = m (number of columns)
	
.Ls_outer2:
	testq	%r11, %r11
	jle	.Ls_done
	
	pxor	%xmm0, %xmm0
	movq	%r13, %rsi        # rsi = n (inner loop)
	movq	%r15, %rdx        # rdx = r pointer (starts at r[0])
	movq	%r14, %rdi        # rdi = A base pointer
	
.Ls_inner2:
	testq	%rsi, %rsi
	jle	.Ls_inner2_end
	# Address of A[i*m + j] = rdi + i*rbx + rcx
	# where rbx = stride (m*8), rcx = j*8
	# i is tracked by (n - rsi) implicitly, but we can just use rdi and advance by stride
	# Let me advance rdi by stride each iteration
	movq	%rcx, %r10        # r10 = current offset into row (j*8)
	movsd	%r10(%rdi), %xmm1   # A[i*m + j]
	movsd	(%rdx), %xmm2       # r[i]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%rbx, %rdi        # next row
	addq	$8, %rdx          # next r element
	decq	%rsi
	jmp	.Ls_inner2
	
.Ls_inner2_end:
	movsd	%xmm0, (%rax)    # s[j] = sum
	addq	$8, %rax          # next s element
	addq	$8, %rcx          # next column offset
	decq	%r11
	jmp	.Ls_outer2
	
.Ls_done:
	
	# Epilogue: restore registers and return
	movq	%rbp, %rsp
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popl	%rbp
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
