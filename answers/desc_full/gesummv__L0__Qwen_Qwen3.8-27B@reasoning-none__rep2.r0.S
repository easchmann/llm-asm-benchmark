	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# System V x86-64 calling convention:
	# %rdi = n
	# %rsi = alpha
	# %rdx = beta
	# %rcx = A
	# %r8  = B
	# %r9  = tmp
	# 8th arg (y) is on the stack at 8(%rsp) after prologue

	# Save callee-saved registers we'll use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	# We also need %rbp? Not necessarily, but let's save it if we use it.
	# Let's use:
	# %rbx = n
	# %r12 = A
	# %r13 = B
	# %r14 = tmp
	# %r15 = y
	# %rax, %rcx, %rdx, %rsi, %r8, %r9 are caller-saved, so we can use them freely.
	# But alpha and beta are in %rsi and %rdx. Let's save them.
	# Actually, let's reorganize:
	# %rbx = n
	# %r12 = A (original %rcx)
	# %r13 = B (original %r8)
	# %r14 = tmp (original %r9)
	# %r15 = y (from stack)
	# %rax = alpha (from %rsi)
	# %rdx = beta (from %rdx) -- but %rdx is caller-saved, we can keep it
	# We need to preserve %rsi (alpha) and %rdx (beta) somehow.
	# Let's move them to other registers.

	# Save alpha and beta
	# %rsi = alpha, %rdx = beta
	# Move alpha to %rax
	mov	%rsi, %rax
	# %rdx = beta, keep it or move to another register
	# Let's use %r11 for beta (caller-saved)
	mov	%rdx, %r11
	# %r10 for alpha (caller-saved)
	mov	%rsi, %r10

	# Now:
	# %rdi = n
	# %r10 = alpha
	# %r11 = beta
	# %rcx = A
	# %r8  = B
	# %r9  = tmp
	# 8(%rsp) = y

	# Move to callee-saved registers
	mov	%rdi, %rbx
	mov	%rcx, %r12
	mov	%r8, %r13
	mov	%r9, %r14
	mov	%rdx, %r11   # Wait, %rdx is beta, but we already moved it. Let me re-examine.
	# Actually, let me restart the register allocation more carefully.

	# On entry:
	# %rdi = n
	# %rsi = alpha
	# %rdx = beta
	# %rcx = A
	# %r8  = B
	# %r9  = tmp
	# [rsp+8] = y

	# After pushing 5 registers, [rsp+40] = y (since 5*8=40 bytes pushed)
	# Wait: push %rbx, %r12, %r13, %r14, %r15 -> 5 pushes = 40 bytes
	# So y is at [rsp + 8 + 40] = [rsp + 48]? No.
	# Original stack: [rsp] = return addr, [rsp+8] = 8th arg (y)
	# After 5 pushes, new rsp = old rsp - 40
	# So y is at new rsp + 40 + 8 = new rsp + 48

	mov	%rdi, %rbx       # %rbx = n
	mov	%rsi, %r10       # %r10 = alpha (caller-saved, but we'll keep it)
	mov	%rdx, %r11       # %r11 = beta
	mov	%rcx, %r12       # %r12 = A
	mov	%r8,  %r13       # %r13 = B
	mov	%r9,  %r14       # %r14 = tmp
	mov	48(%rsp), %r15   # %r15 = y

	# Now loop over i from 0 to n-1
	# %rbx = n
	mov	$0, %rax         # %rax = i (loop counter)

.Louter_loop:
	cmp	%rax, %rbx
	jge	.Ldone

	# For iteration i:
	# tmp + i*8
	# A + i*n*8 = A + i*n (since each element is 8 bytes, so i*n elements -> i*n*8 bytes)
	# B + i*n*8
	# x + j*8
	# y + i*8

	# Compute base pointers for this row
	# row_offset = i * n * 8
	# We'll compute i*n in %rax, then multiply by 8 or use lea/scale.

	mov	%rax, %rcx       # %rcx = i
	mov	%rbx, %r8        # %r8 = n
	imul	%r8, %rcx       # %rcx = i * n
	mov	%rcx, %r11       # save i*n in %r11
	shl	$3, %rcx         # %rcx = i * n * 8 (byte offset)

	leaq	(%r12, %rcx), %r8    # %r8 = A + i*n*8 (start of row i in A)
	leaq	(%r13, %rcx), %r12   # %r12 = B + i*n*8 (start of row i in B)
	leaq	(%r14, %rax, 8), %rdx # %rdx = tmp + i*8
	leaq	(%r15, %rax, 8), %rsi # %rsi = y + i*8

	# Initialize tmp[i] = 0.0 and y[i] = 0.0
	movsd	(%rdx), %xmm0
	# Actually, we want to SET them to 0, not read.
	# Let's use xor or movq $0
	movsd	$Lzero, %xmm0
	movsd	%xmm0, (%rdx)
	movsd	%xmm0, (%rsi)

	# Inner loop: j from 0 to n-1
	# %r11 = i * n (number of elements)
	# We'll use %rcx as j counter
	mov	$0, %rcx         # j = 0

.Linner_loop:
	cmp	%rcx, %r11
	jge	.Linner_done

	# x[j]
	# A[i*n + j] = %r8 + j*8
	# B[i*n + j] = %r12 + j*8

	# Load x[j]
	movsd	(%r9, %rcx, 8), %xmm0   # %xmm0 = x[j]

	# Load A[i*n + j]
	movsd	(%r8, %rcx, 8), %xmm1   # %xmm1 = A[i*n+j]
	mulsd	%xmm0, %xmm1            # %xmm1 = A[i*n+j] * x[j]
	movsd	(%rdx), %xmm2
	addsd	%xmm1, %xmm2            # %xmm2 = tmp[i] + A[i*n+j]*x[j]
	movsd	%xmm2, (%rdx)           # tmp[i] = %xmm2

	# Load B[i*n + j]
	movsd	(%r12, %rcx, 8), %xmm1  # %xmm1 = B[i*n+j]
	mulsd	%xmm0, %xmm1            # %xmm1 = B[i*n+j] * x[j]
	movsd	(%rsi), %xmm3
	addsd	%xmm1, %xmm3            # %xmm3 = y[i] + B[i*n+j]*x[j]
	movsd	%xmm3, (%rsi)           # y[i] = %xmm3

	incl	%rcx
	jmp	.Linner_loop

.Linner_done:
	# y[i] = alpha * tmp[i] + beta * y[i]
	# tmp[i] is at (%rdx)
	# y[i] is at (%rsi)
	# alpha in %r10, beta in %r11

	movsd	(%rdx), %xmm0           # %xmm0 = tmp[i]
	movsd	%r10, %xmm1             # %xmm1 = alpha
	mulsd	%xmm0, %xmm1            # %xmm1 = alpha * tmp[i]

	movsd	(%rsi), %xmm0           # %xmm0 = y[i]
	movsd	%r11, %xmm2             # %xmm2 = beta
	mulsd	%xmm0, %xmm2            # %xmm2 = beta * y[i]

	addsd	%xmm2, %xmm1            # %xmm1 = alpha*tmp[i] + beta*y[i]
	movsd	%xmm1, (%rsi)           # y[i] = %xmm1

	# Next i
	incl	%rax
	jmp	.Louter_loop

.Ldone:
	# Restore callee-saved registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	gesummv, .-gesummv

	.section	.rodata
.Lzero:
	.zero	8

	.ident	"GCC: (x86_64) gesummv"
