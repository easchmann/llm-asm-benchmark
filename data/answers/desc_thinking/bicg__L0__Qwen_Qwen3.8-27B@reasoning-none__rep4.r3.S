	.text
	.globl bicg
	.p2align 4

bicg:
	# Args (System V ABI x86-64):
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

	# Save callee-saved registers and set up stack for r
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	push %r10
	push %r9          # save r (7th arg) on stack so we can access it safely

	# After 8 pushes, the 7th arg (r) is at [rsp+0]
	# Load args into callee-saved / scratch registers
	mov %rdi, %rbx       # rbx = m
	mov %rsi, %r12       # r12 = n
	mov %rdx, %r13       # r13 = A
	mov %rcx, %r14       # r14 = s
	mov %r8,  %r15       # r15 = q
	mov %r9,  %r11       # r11 = p (was in r9, now we load from stack? No, r9 is still valid before push)
	# Wait, r9 was pushed. Let me re-think.
	# Actually, when we push r9, the value is on stack. But r9 register still holds the value until we overwrite it.
	# Let's just load r from the stack after all pushes.

	# Reload from registers (they are still valid since we haven't clobbered them)
	# r9 still holds p's pointer? No, we pushed it but the register still has the value.
	# Actually, push doesn't change the register value. So r9 still has p.
	# But we need r, which is the 7th arg, originally at [original_rsp+8].
	# After 8 pushes, the original [rsp+8] is now at [rsp+8] relative to original rsp,
	# which is [rsp + 64 - 8] = [rsp+56]? No.
	
	# Let's count: we pushed 8 registers (rbx, r12, r13, r14, r15, r11, r10, r9).
	# So rsp decreased by 8*8 = 64 bytes.
	# The 7th arg was at [original_rsp + 8].
	# original_rsp = current_rsp + 64.
	# So 7th arg is at [current_rsp + 64 + 8] = [current_rsp + 72]? No.
	# Wait: original [rsp+0] = return address, [rsp+8] = 7th arg.
	# After 8 pushes, new rsp = original_rsp - 64.
	# So original [rsp+8] is now at [new_rsp + 64 + 8]? No.
	# Let me think again. 
	# Before push: rsp points to return address. [rsp+8] = 7th arg.
	# After 1st push (rbx): rsp -= 8. [rsp] = rbx value. [rsp+8] = return address. [rsp+16] = 7th arg.
	# After 8 pushes: rsp = original_rsp - 64.
	# The 7th arg was at original_rsp + 8.
	# In terms of new rsp: new_rsp + 64 + 8 = new_rsp + 72.
	# So r is at [rsp + 72].

	mov %r9, %r11       # r11 = p (r9 still holds p's address)
	mov 72(%rsp), %r10   # r10 = r (7th arg, at offset 72 from current rsp)

	# Zero out s[0..m-1]
	xorpd %xmm0, %xmm0
	movq %rbx, %rcx
.Lzero_s:
	cmpq $0, %rcx
	jle .Lzero_s_done
	lea (%r14,%rcx,8), %rdx
	movsd %xmm0, (%rdx)
	decq %rcx
	jmp .Lzero_s
.Lzero_s_done:

	# Outer loop: i = 0 to n-1
	movq $0, %rcx        # i = 0
.Louter:
	cmpq %r12, %rcx
	jae .Lfinish

	# q[i] = 0.0
	lea (%r15,%rcx,8), %rax
	movsd %xmm0, (%rax)
	movsd (%rax), %xmm1   # xmm1 = q[i] accumulator = 0.0

	# r_i = r[i]
	lea (%r10,%rcx,8), %rax
	movsd (%rax), %xmm2   # xmm2 = r[i]

	# A_row = A + i * m
	movq %rcx, %r8
	imulq %rbx, %r8
	lea (%r13,%r8,8), %r8   # r8 = pointer to A[i*m]

	# Inner loop: j = 0 to m-1
	movq $0, %rdx          # j = 0
.Linner:
	cmpq %rbx, %rdx
	jae .Linner_done

	# a = A[i*m + j] = A_row[j]
	lea (%r8,%rdx,8), %rax
	movsd (%rax), %xmm3    # xmm3 = A[i*m+j]

	# s[j] += r_i * a
	movsd %xmm2, %xmm4     # xmm4 = r_i
	mulsd %xmm3, %xmm4     # xmm4 = r_i * a
	lea (%r14,%rdx,8), %r9
	movsd (%r9), %xmm5     # xmm5 = s[j]
	addsd %xmm4, %xmm5     # xmm5 = s[j] + r_i * a
	movsd %xmm5, (%r9)    # s[j] = xmm5

	# q_acc += a * p[j]
	lea (%r11,%rdx,8), %r9
	movsd (%r9), %xmm5     # xmm5 = p[j]
	mulsd %xmm3, %xmm5     # xmm5 = a * p[j]
	addsd %xmm5, %xmm1     # q_acc += a * p[j]

	incq %rdx
	jmp .Linner
.Linner_done:

	# Store q[i] = q_acc
	lea (%r15,%rcx,8), %rax
	movsd %xmm1, (%rax)

	incq %rcx
	jmp .Louter
.Lfinish:

	# Restore callee-saved registers
	popq %r9
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
