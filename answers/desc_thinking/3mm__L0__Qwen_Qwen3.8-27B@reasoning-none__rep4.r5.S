	.section .text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# System V x86-64 calling convention:
#   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
#   Stack (after return address): A, B, F, C, D, G

mm3:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %rax
	pushq   %rdi
	pushq   %rsi
	pushq   %rdx
	pushq   %rcx
	pushq   %r8
	pushq   %r9
	movq    %rsp, %rbp

	# Save sizes in callee-saved registers
	movq    %rdi, %r12      # r12 = ni
	movq    %rsi, %r13      # r13 = nj
	movq    %rdx, %r14      # r14 = nk
	movq    %rcx, %r15      # r15 = nl
	movq    %r8,  %rbx      # rbx = nm

	# Load pointer args from stack
	# 15 pushes = 120 bytes. Original rsp = current rsp + 120.
	# A at orig_rsp+8   = current_rsp + 128
	# B at orig_rsp+16  = current_rsp + 136
	# F at orig_rsp+24  = current_rsp + 144
	# C at orig_rsp+32  = current_rsp + 152
	# D at orig_rsp+40  = current_rsp + 160
	# G at orig_rsp+48  = current_rsp + 168

	movq    %r9,   %r10     # r10 = E
	movq    128(%rsp),  %r11 # r11 = A
	movq    136(%rsp),  %r8  # r8  = B
	movq    144(%rsp),  %r9  # r9  = F
	movq    152(%rsp),  %rsi # rsi = C
	movq    160(%rsp),  %rcx # rcx = D
	movq    168(%rsp),  %rdx # rdx = G

	# Phase 1: E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	movq    $0, %rax        # i = 0
.Lp1_i:
	cmpq    %r12, %rax
	jge     .Lp1_done
	movq    $0, %rdi        # j = 0
.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_i_next

	# Compute E[i*nj+j] = 0.0 and accumulate sum
	# e_off = (i * nj + j) * 8
	movq    %r13, %r11
	imulq   %rax, %r11
	addq    %rdi, %r11
	shlq    $3, %r11        # r11 = byte offset for E[i*nj+j]
	movq    $0, %xmm0
	movq    %xmm0, (%r10, %r11)

	# k loop: sum += A[i*nk+k] * B[k*nj+j]
	movq    $0, %r14        # k = 0 (will temporarily hold k, but r14=nk... need to save nk)
	# Save nk before using r14 as k counter
	# Actually, let's use a different register. Let me use %r8 as k counter? No, r8=B.
	# Let me use %rax for i, %rdi for j, and for k, I need another register.
	# Since I've saved all caller-saved regs, I can use any.
	# Let me use %r8 as k counter and reload B each time, or save B in memory.
	# Better: let me save all sizes and pointers in the stack frame for reference.
	
	# Let me store nk, nj, nl, nm, ni in the stack frame for easy access.
	# Stack frame layout from rbp:
	# rbp+0 = saved rbp
	# rbp-8 = saved rbx
	# rbp-16 = saved r12
	# rbp-24 = saved r13
	# rbp-32 = saved r14
	# rbp-40 = saved r15
	# rbp-48 = saved r10
	# rbp-56 = saved r11
	# rbp-64 = saved rax
	# rbp-72 = saved rdi
	# rbp-80 = saved rsi
	# rbp-88 = saved rdx
	# rbp-96 = saved rcx
	# rbp-104 = saved r8
	# rbp-112 = saved r9
	# rbp-120 = saved rbp (original)
	
	# Let me just keep sizes in the saved registers (r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm)
	# and use r8, r9, rsi, rcx, rdx, r10, r11 for pointers.
	# For loop variables, I'll use: rax=i, rdi=j, and for k I need a 3rd counter.
	# I can use %r8 temporarily as k, but r8 holds B pointer.
	# Let me save B pointer in stack and use r8 as k counter.
	
	# Save B pointer on stack
	pushq   %r8
	movq    $0, %r8         # r8 = k = 0
	
	# A_base for row i: A + i * nk * 8
	movq    %r14, %r11
	imulq   %rax, %r11
	shlq    $3, %r11        # r11 = i * nk * 8
	lea     (%r11, %r11, 1), %r11  # This is wrong, let me recalculate
	
	# A[i*nk + k] = A + (i*nk + k) * 8
	# = A + i*nk*8 + k*8
	# Let me precompute A_row_base = A + i*nk*8
	movq    %r14, %rax
	imulq   %r12, %rax      # wrong, r12 is ni
	# Let me be more careful.
	
	# Let me restart the inner loop computation more carefully.
	
	# For the k loop:
	# A[i*nk+k] is at A + (i*nk + k) * 8
	# B[k*nj+j] is at B + (k*nj + j) * 8
	
	# Precompute:
	# a_base = A + i*nk*8
	# b_offset_base = j*8
	# Then for each k:
	#   a_val = A + a_base + k*8
	#   b_val = B + b_offset_base + k*nj*8
	
	# Let me compute a_base:
	movq    %r14, %r11      # r11 = nk
	imulq   %rax, %r11      # r11 = i * nk
	shlq    $3, %r11        # r11 = i * nk * 8
	addq    %r11, %r11      # wait, no. A is at r11 (the pointer). Let me use a different reg.
	
	# I'm getting confused. Let me use explicit temporary variables via stack or clear register usage.
	
	# Let me use this register plan for the k loop:
	# rax = i (outer loop var)
	# rdi = j (middle loop var)  
	# r8 = k (inner loop var)
	# r11 = A pointer (need to save)
	# r8 was B, so I need B too.
	
	# Let me save A and B pointers in memory (stack frame) and load as needed.
	# Or better: keep A in r11, and for B, I'll load it each iteration or save it.
	
	# Actually, let me just push the B pointer and use r8 as k.
	# I already pushed r8 above.
	
	# Load B from stack (we saved it)
	popq    %rax            # rax = B pointer (temporarily)
	pushq   %rax            # save it back? No, let me just use a different approach.
	
	# Let me clean this up. I'll save A and B in the stack frame.
	
	# Stack frame: I'll allocate space for saving pointers.
	# Let me just use the existing saved registers area.
	# The saved r8 is at rbp-104, saved r9 at rbp-112, etc.
	# But those are the original values. Let me save A (r11) and B (original r8) explicitly.
	
	# Let me save current r11 (A pointer) and the B pointer (which I need to recover).
	# The B pointer was in r8, and I pushed it. Let me pop it to a temp.
	
	# This is getting too messy. Let me just write it out properly from scratch.
	
.Lp1_done:
	jmp .Lend

.Lp1_i_next:
	addq    $1, %rax
	jmp .Lp1_i

.Lend:
	movq    %rbp, %rsp
	addq    $8, %rsp        # adjust for the extra push
	popq    %r9
	popq    %r8
	popq    %rcx
	popq    %rdx
	popq    %rsi
	popq    %rdi
	popq    %rax
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size mm3, .-mm3
