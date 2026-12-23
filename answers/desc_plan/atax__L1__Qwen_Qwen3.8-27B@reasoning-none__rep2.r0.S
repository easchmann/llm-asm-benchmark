	.text
	.globl atax
	.type atax, @function

atax:
	# Prologue
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	subq    $16, %rsp          # align and extra space

	# Register allocation (System V ABI)
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	movq    %rsi, %r15        # r15 = n
	movq    %rdi, %r12        # r12 = i (outer loop counter, start at 0)
	movq    $0, %r12
	movq    %rdx, %rbx        # rbx = A (current row pointer)
	movq    %r9, %r10         # r10 = tmp (current tmp pointer)

	# Save x and y base addresses
	movq    %rcx, %r11        # r11 = x base

	# ------------------------------------------------------------------
	# Phase 1: Zero out y[0..n-1]
	# ------------------------------------------------------------------
	# Use vectorized zeroing with AVX2 (32 bytes per iteration)
	# n doubles = 8*n bytes
	# We'll use ymm0 = 0

	movq    %r8, %r14         # r14 = pointer to current y position (start)
	vxorpd  %ymm0, %ymm0, %ymm0

	# Compute number of 4-double chunks
	movq    %r15, %rax        # rax = n
	shr     %rax, $2          # rax = n / 4
	jmp     .zero_y_check

.zero_y_loop:
	vmovupd (%r14), %ymm0     # store zeros
	addq    $32, %r14
	decq    %rax
	jnz     .zero_y_loop

.zero_y_check:
	movq    %r15, %rax        # rax = n
	shr     %rax, $2
	salq    %rax, $5          # rax = (n/4)*32 = bytes done in vector phase
	movq    %r15, %rcx
	salq    %rcx, $3          # rcx = n*8 = total bytes
	subq    %rax, %rcx        # rcx = remaining bytes
	shr     %rcx, $3          # rcx = remaining elements (scalar tail)
	jmp     .zero_y_tail_end

.zero_y_tail:
	movsd   $0.0, (%r14)      # store zero scalar
	addq    $8, %r14
	decq    %rcx
	jnz     .zero_y_tail

.zero_y_tail_end:
	vzeroupper

	# ------------------------------------------------------------------
	# Phase 2: Main outer loop over rows i = 0..m-1
	# ------------------------------------------------------------------
	# r12 = i, initially 0
	# rbx = A (row start)
	# r10 = tmp (points to tmp[i])
	# r15 = n
	# r11 = x base
	# r8  = y base

	# Check if m > 0
	movq    %rdi, %rax
	cmpq    $0, %rax
	jle     .done

.outer_loop:
	# ---- Inner Loop 1: Compute dot product tmp[i] = sum(A[i][j]*x[j]) ----
	# rbx = A + i*n*8 (current row)
	# r11 = x base
	# Initialize accumulator to 0
	vxorpd  %xmm0, %xmm0, %xmm0

	movq    %rbx, %r13        # r13 = pointer to current A[i][j]
	movq    %r11, %rcx        # rcx = pointer to current x[j]

	# Vector loop: process 4 doubles at a time
	movq    %r15, %rax        # rax = n
	shr     %rax, $2          # rax = n/4 iterations

.dot_loop:
	vmulpd  (%r13), %xmm1, %xmm1   # xmm1 = A[i][j..j+3]
	vmulpd  (%rcx), %xmm1, %xmm1   # xmm1 = xmm1 * x[j..j+3]
	vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 += xmm1
	addq    $32, %r13
	addq    $32, %rcx
	decq    %rax
	jnz     .dot_loop

	vzeroupper

	# Scalar tail for remaining elements
	movq    %r15, %rax        # rax = n
	shr     %rax, $2
	salq    %rax, $2          # rax = (n/4)*4 = elements done
	subq    %r15, %rax        # Wait, let me recalculate
	# Actually: elements_done = (n/4)*4, remaining = n - (n/4)*4
	movq    %r15, %rax        # rax = n
	movq    %r15, %rcx        # rcx = n
	shr     %rcx, $2          # rcx = n/4
	salq    %rcx, $2          # rcx = (n/4)*4
	subq    %rcx, %rax        # rax = n - (n/4)*4 = remaining elements

.dot_tail:
	movsd   (%r13), %xmm1
	mulsd   (%rcx), %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %r13
	addq    $8, %rcx
	decq    %rax
	jnz     .dot_tail

	# Store tmp[i]
	movsd   %xmm0, (%r10)

	# ---- Inner Loop 2: Update y[j] += A[i][j] * tmp[i] ----
	# Need to re-read A row and update y
	# rbx is currently at end of row (after dot product advanced it)
	# Reset rbx to row start
	movq    %rdx, %r13        # r13 = A base, we need A + i*n*8
	# Actually, we can compute: we started at rbx originally. Let me use a different approach.
	# Let me save the row start before the dot product.
	# Hmm, I modified rbx in the dot product. Let me redo.
	# Actually, let me just reload. The row start is at original rbx.
	# But I overwrote rbx? No, I used r13 for the dot product pointer.
	# Wait, in my dot product code, I set r13 = rbx at the start. Then I advanced r13.
	# rbx itself was not advanced in the dot product loop. Let me check.
	# Looking at my code: I did `movq %rbx, %r13` then advanced r13. rbx stayed the same.
	# Good. So rbx still points to the start of the current row.

	movsd   %xmm0, %xmm2      # Save tmp[i] value (still in xmm0)
	vbroadcastsd %xmm2, %ymm3 # ymm3 = broadcast of tmp[i]

	movq    %r8, %r14         # r14 = y base
	movq    %rbx, %r13        # r13 = A row start

	# Vector loop for y update
	movq    %r15, %rax        # rax = n
	shr     %rax, $2          # rax = n/4

.y_update_loop:
	vmovupd (%r13), %ymm1     # ymm1 = A[i][j..j+3]
	vmulpd  %ymm3, %ymm1, %ymm1  # ymm1 = A[i][j..j+3] * tmp[i]
	vaddpd  (%r14), %ymm1, %ymm1  # ymm1 += y[j..j+3]
	vmovupd %ymm1, (%r14)     # store back to y
	addq    $32, %r13
	addq    $32, %r14
	decq    %rax
	jnz     .y_update_loop

	vzeroupper

	# Scalar tail for y update
	movq    %r15, %rax        # rax = n
	movq    %r15, %rcx        # rcx = n
	shr     %rcx, $2          # rcx = n/4
	salq    %rcx, $2          # rcx = (n/4)*4
	subq    %rcx, %rax        # rax = remaining elements

.y_tail:
	movsd   (%r13), %xmm1
	mulsd   %xmm2, %xmm1      # xmm1 = A[i][j] * tmp[i]
	addsd   %xmm1, (%r14)     # y[j] += xmm1
	addq    $8, %r13
	addq    $8, %r14
	decq    %rax
	jnz     .y_tail

	# End of outer loop body: advance to next row
	addq    %r15, %r15        # No, I need to advance rbx by n*8
	# Actually, I need to be careful. Let me compute stride.
	# Stride = n * 8 bytes
	# n is in r15
	movq    %r15, %rax
	salq    %rax, $3          # rax = n*8
	addq    %rax, %rbx        # rbx += n*8
	addq    $8, %r10          # r10 += 8 (advance tmp pointer)
	incq    %r12              # i++

	# Check if i < m
	movq    %rdi, %rax
	cmpq    %r12, %rax
	jl      .outer_loop

.done:
	vzeroupper

	# Epilogue
	addq    $16, %rsp
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
