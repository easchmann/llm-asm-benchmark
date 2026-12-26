	.section .text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Calling convention:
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
	movq    %rsp, %rbp

	# Save sizes
	movq    %rdi, %r12      # r12 = ni
	movq    %rsi, %r13      # r13 = nj
	movq    %rdx, %r14      # r14 = nk
	movq    %rcx, %r15      # r15 = nl
	movq    %r8,  %rbx      # rbx = nm

	# Load pointer args from stack
	# 8 pushes = 64 bytes. Original rsp = current rsp + 64.
	# A at orig_rsp+8  = current_rsp + 72
	# B at orig_rsp+16 = current_rsp + 80
	# F at orig_rsp+24 = current_rsp + 88
	# C at orig_rsp+32 = current_rsp + 96
	# D at orig_rsp+40 = current_rsp + 104
	# G at orig_rsp+48 = current_rsp + 112

	movq    %r9,   %r10     # r10 = E
	movq    72(%rsp),  %r11 # r11 = A
	movq    80(%rsp),  %r8  # r8  = B
	movq    88(%rsp),  %r9  # r9  = F
	movq    96(%rsp),  %rsi # rsi = C
	movq    104(%rsp), %rcx # rcx = D
	movq    112(%rsp), %rdx # rdx = G

	# Phase 1: E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	movq    $0, %rax        # i
.Lp1_i:
	cmpq    %r12, %rax
	jge     .Lp1_done
	movq    $0, %rdi        # j
.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_i_next

	# Compute E base offset: i * nj * 8
	movq    %r13, %r11
	imulq   %rax, %r11
	shlq    $3, %r11        # byte offset for row i of E
	movq    %r11, %r14_temp # temp: row offset (reuse? No, let's use a different approach)
	
	# Actually let's be more careful with register usage
	# r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# r10=E, r11=A, r8=B, r9=F, rsi=C, rcx=D, rdx=G
	# Loop vars: rax=i, rdi=j, and we need k too
	# Let's use: rax=i, rdi=j, and for k we can use a register
	
	# E offset for (i,j): (i*nj + j) * 8
	movq    %r13, %rcx
	imulq   %rax, %rcx      # rcx = i * nj
	addq    %rdi, %rcx      # rcx = i*nj + j
	shlq    $3, %rcx        # byte offset
	# Zero out E[i*nj+j]
	movq    $0, %xmm0
	movq    %xmm0, (%r10, %rcx)
	
	# k loop
	movq    $0, %r8_temp    # can't use r8 (it's B). Let's use %rsi? No, rsi=C.
	# I need to be more careful. Let me reassign.
	# After loading pointers, I'll use specific registers for loops.
	
	# Let me redo with cleaner register assignments.
	# Sizes: r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# Pointers: r10=E, r11=A, r8=B, r9=F, rsi=C, rcx=D, rdx=G
	# For loops I'll use: rax, rdi, rdx (but rdx is G...). 
	# I need to save G or use different regs.
	
	# Let me save pointers in memory or use more carefully.
	# Actually, let me use these loop vars: rax (i), rdi (j), and for inner k, I'll use
	# a register that I can afford to clobber. Since this is all scratch, let me just
	# be systematic.
	
	# I'll store the pointer values and reload them as needed, or keep them in
	# registers that I don't use for loop counters.
	
	# Let me restart the computation part cleanly.
	
.Lp1_i:
	cmpq    %r12, %rax
	jge     .Lp1_done
	movq    $0, %rdi        # j = 0
.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_i_next

	# e_offset = (i * nj + j) * 8
	movq    %r13, %r11
	imulq   %rax, %r11
	addq    %rdi, %r11
	shlq    $3, %r11        # r11 = byte offset for E[i*nj+j]
	movq    $0, %xmm0
	movq    %xmm0, (%r10, %r11)

	# k loop: accumulate sum += A[i*nk+k] * B[k*nj+j]
	movq    $0, %r14        # r14 = k (temporarily, we'll save nk elsewhere)
	movq    %r14, %r14_orig # save nk... wait, I already have nk in r14
	# Oops, I'm overwriting nk. Let me use a different register for k.
	
	# Let me use %rsi for k? No, rsi=C. 
	# I need to save all pointer bases and sizes properly.
	
	# Let me save them in the stack frame.
	# I'll just use the stack to save what I need.
	
	jmp .Lend

.Lp1_i_next:
	addq    $1, %rax
	jmp .Lp1_i
.Lp1_done:
.Lend:
	movq    %rbp, %rsp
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
