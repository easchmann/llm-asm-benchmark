	.text
	.globl spmv
	.type spmv, @function

spmv:
	# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
	#
	# System V x86-64 calling convention:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rsp+8] = y
	#
	# We need to save callee-saved registers if we use them.
	# We'll use r10, r11, r12, r13, r14, r15, rbx, rbp as needed.

	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    16(%rbp), %rax   # y pointer
	movq    16(%rbp), %r14   # y pointer again (or use rax)

	# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
	# Let's reload from stack since registers may have been clobbered
	# Actually, let me be more careful. Let me save the incoming arguments first.

	# Let me redo this properly.
	movq    %rdi, %r15       # save nrows
	movq    %rsi, %r13       # save ncols (though not directly needed)
	movq    %rdx, %r12       # save rowptr
	movq    %rcx, %r10       # save col
	movq    %r8, %r11        # save val
	movq    %r9, %r9         # x is in r9, keep it

	# y is at [rsp+8] relative to original rsp. 
	# After our pushes, original rsp is at rbp-8 (since we did push rbp, then 5 more pushes = 6 pushes = 48 bytes)
	# Actually: push rbp (rsp -= 8), push rbx (rsp -= 8), push r12 (rsp -= 8), push r13 (rsp -= 8), push r14 (rsp -= 8), push r15 (rsp -= 8)
	# So original rsp = rbp - 8*5 = rbp - 40? No wait.
	# push rbp: rsp becomes old_rsp - 8, rbp = old_rsp
	# Then push rbx: rsp -= 8
	# push r12: rsp -= 8
	# push r13: rsp -= 8
	# push r14: rsp -= 8
	# push r15: rsp -= 8
	# Total 6 pushes = 48 bytes. So old_rsp = rsp + 48. But rbp = old_rsp.
	# So old_rsp = rbp. Wait no. push rbp saves old rsp into new rsp, and rbp gets old rsp.
	# So rbp = old_rsp. Then we push 5 more registers, so current rsp = rbp - 40.
	# The y pointer was at [old_rsp + 8] = [rbp + 8].

	movq    8(%rbp), %r14    # y pointer

	# Now let's loop over rows
	# For row i:
	#   rowptr[i] to rowptr[i+1]-1 are the nonzeros
	#   For each nonzero: y[i] += val[k] * x[col[k]]

	# Let's use a simple loop
	movq    $0, %rcx         # row index i
	jmp     .row_loop_check

.row_loop_body:
	# i is in %rcx
	movq    (%r12,%rcx,8), %rax       # rowptr[i]
	movq    8(%r12,%rcx,8), %rax      # rowptr[i+1]
	# Wait, I need both. Let me redo.

	movq    (%r12,%rcx,8), %rax       # rowptr[i]
	movq    8(%r12,%rcx,8), %rbx      # rowptr[i+1]

	# Now loop over nonzeros from rowptr[i] to rowptr[i+1]-1
	# For each: y[i] += val[k] * x[col[k]]

	# Load y[i] into xmm0
	movsd   (%r14,%rcx,8), %xmm0

	movq    %rax, %r11       # current index k
	movq    %rbx, %r13       # end index

.nz_loop:
	cmpq    %r13, %r11
	jge     .nz_done

	# col[k]
	movq    (%r10,%r11,8), %r12
	# x[col[k]]
	movsd   (%r9,%r12,8), %xmm1
	# val[k]
	mulsd   (%r8,%r11,8), %xmm1
	# y[i] += val * x
	addsd   %xmm1, %xmm0

	incq    %r11
	jmp     .nz_loop

.nz_done:
	movsd   %xmm0, (%r14,%rcx,8)

	incl    %rcx

.row_loop_check:
	cmpq    %r15, %rcx       # compare with nrows
	jl      .row_loop_body

	# Clean up
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size spmv, .-spmv
