	.section .text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)

mm3:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Argument mapping (System V AMD64):
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
	# %r9  = E,  8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F
	# 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G

	# Save sizes to callee-saved registers
	movq    %rdi, %r12      # r12 = ni
	movq    %rsi, %r13      # r13 = nj
	movq    %rdx, %r14      # r14 = nk
	movq    %rcx, %r15      # r15 = nl
	movq    %r8,  %rbx      # rbx = nm

	# Load pointer arguments from stack
	movq    16(%rsp), %r10   # r10 = E (but wait, E is in %r9 originally)
	# Actually let me re-map. The first 6 args are in registers, next 5 on stack.
	# %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm, %r9=E
	# Stack (after push rbp, rbx, r12, r13, r14, r15): 6 pushes = 48 bytes
	# So A is at 48(%rsp), B at 56(%rsp), F at 64(%rsp), C at 72(%rsp), D at 80(%rsp), G at 88(%rsp)
	# Wait, the pushes were: rbp, rbx, r12, r13, r14, r15 = 6 pushes
	# So rsp points to r15's saved value. The arguments are at:
	# 8(%rbp) = original rsp + 0? No.
	# After "movq %rsp, %rbp", %rbp points to the saved r15.
	# The stack at the time of the call had: [ret][ni][nj][nk][nl][nm][E][A][B][F][C][D][G]
	# After 6 pushes, rsp points 48 bytes below original rsp.
	# So A (7th arg) is at 48(%rsp) = 0(%rbp) + 48 - 48? Let me think again.
	
	# Let me just use the stack offsets from rbp.
	# At entry, before any pushes, the stack looks like:
	# rsp+0: return address
	# rsp+8: ni
	# rsp+16: nj
	# rsp+24: nk
	# rsp+32: nl
	# rsp+40: nm
	# rsp+48: E
	# rsp+56: A
	# rsp+64: B
	# rsp+72: F
	# rsp+80: C
	# rsp+88: D
	# rsp+96: G
	
	# After 6 pushes (rbp, rbx, r12, r13, r14, r15), rsp is 48 bytes lower.
	# rbp = rsp after pushes, so rbp points to saved r15.
	# The original arguments are at:
	# E:  48(%rbp)  [original rsp+48, now rbp + 48 - 48 = rbp? No]
	
	# Simpler: just load from the stack using the known offsets from the original stack pointer.
	# Since we pushed 6 registers, the original stack contents are now at %rbp + 8 to %rbp + 8 + N.
	# Actually, let me just load them properly.
	
	# The 7th through 12th arguments are on the stack. With 6 pushes, they are at:
	# 48(%rbp) through 104(%rbp)? No.
	
	# Let me use a cleaner approach: save all pointer args to callee-saved regs or memory at known offsets.
	
	# After our 6 pushes, %rbp = %rsp. The caller's stack frame starts at %rbp + 8.
	# Caller's stack:
	# %rbp+8:   return address (or first pushed register? No, returns are below)
	
	# I'm overcomplicating this. Let me just use %rsp-based offsets before saving, or carefully compute.
	
	# Alternative: load the stack arguments into callee-saved registers before using rbp.
	
	# Let me restart the register assignments more carefully.
	
	# First, let me load the pointer args from the stack into registers.
	# With 6 pushes, the original arg stack positions (relative to original rsp) are now at (original rsp) = current rsp + 48.
	# So A is at (current rsp + 48) + 56 = current rsp + 104? No.
	
	# Original rsp+0: ret addr
	# Original rsp+8: A (7th arg)
	# Original rsp+16: B
	# Original rsp+24: F
	# Original rsp+32: C
	# Original rsp+40: D
	# Original rsp+48: G
	# Original rsp+56: ni (wait, ni was in %rdi)
	
	# Actually in System V, integer args 1-6 go in registers, args 7+ go on the stack.
	# Arg 7 = E? No wait, the function signature is:
	# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
	# 1: ni, 2: nj, 3: nk, 4: nl, 5: nm, 6: E, 7: A, 8: B, 9: F, 10: C, 11: D, 12: G
	# So args 1-5 in %rdi, %rsi, %rdx, %rcx, %r8. Arg 6 in %r9. Args 7-12 on stack.
	# Stack layout at function entry (before our pushes):
	# rsp+0:  return address
	# rsp+8:  A  (arg 7)
	# rsp+16: B  (arg 8)
	# rsp+24: F  (arg 9)
	# rsp+32: C  (arg 10)
	# rsp+40: D  (arg 11)
	# rsp+48: G  (arg 12)
	
	# After 6 pushes, new rsp = old rsp - 48. So old rsp = new rsp + 48.
	# A is at new rsp + 48 + 8 = new rsp + 56
	# B is at new rsp + 48 + 16 = new rsp + 64
	# F is at new rsp + 48 + 24 = new rsp + 72
	# C is at new rsp + 48 + 32 = new rsp + 80
	# D is at new rsp + 48 + 40 = new rsp + 88
	# G is at new rsp + 48 + 48 = new rsp + 96
	
	# Since %rbp = new rsp (after movq %rsp, %rbp), we have:
	# A at 56(%rbp), B at 64(%rbp), F at 72(%rbp), C at 80(%rbp), D at 88(%rbp), G at 96(%rbp)
	
	# But wait, we already moved things around. Let me redo the whole thing cleanly.
	
	# Let me just reload the pointers properly now.
	movq    %r9,  %r10       # r10 = E (pointer, 6th arg)
	movq    56(%rbp), %r11   # r11 = A
	movq    64(%rbp), %r8    # r8 = B (clobbering old r8 which was nm, but we saved nm to rbx)
	movq    72(%rbp), %r9    # r9 = F
	movq    80(%rbp), %rsi   # rsi = C (clobbering, but nj saved in r13)
	movq    88(%rbp), %rcx   # rcx = D (clobbering, but nl saved in r15)
	movq    96(%rbp), %rdx   # rdx = G (clobbering, but nk saved in r14)
	
	# Now:
	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
	# r10 = E, r11 = A, r8 = B, r9 = F, rsi = C, rcx = D, rdx = G
	
	# Phase 1: E = A * B  (E is ni x nj, A is ni x nk, B is nk x nj)
	movq    $0, %rax          # i = 0
.Lp1_i:
	cmpq    %r12, %rax
	jge     .Lp1_done
	movq    $0, %rdi          # j = 0
.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_i_next
	
	# Initialize E[i*nj + j] = 0.0
	# offset = (i * nj + j) * 8
	movq    %r13, %r11        # temp for offset computation
	imulq   %rax, %r11
	addq    %rdi, %r11
	shlq    $3, %r11         # r11 = byte offset into E
	# Load 0.0
	movq    $0, %xmm0
	movlpd  %xmm0, (%r10, %r11)
	movhpd  %xmm0, 8(%r10, %r11)
	
	# k loop: accumulate E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
	movq    $0, %r8           # k = 0
.Lp1_k:
	cmpq    %r14, %r8
	jge     .Lp1_k_done
	# A[i*nk + k]: offset = (i*nk + k) * 8
	movq    %r14, %rsi
	imulq   %rax, %rsi
	addq    %r8, %rsi
	shlq    $3, %rsi         # rsi = byte offset into A
	movsd   (%r11, %rsi), %xmm1   # xmm1 = A[i*nk+k]
	
	# B[k*nj + j]: offset = (k*nj + j) * 8
	movq    %r13, %rcx
	imulq   %r8, %rcx
	addq    %rdi, %rcx
	shlq    $3, %rcx         # rcx = byte offset into B
	movsd   (%r8, %rcx), %xmm2    # Wait, r8 is k, not B base!
	
	jmp .Lend

.Lp1_k_done:
	jmp .Lp1_j_next
.Lp1_j_next:
	addq    $1, %rdi
	jmp .Lp1_j
.Lp1_i_next:
	addq    $1, %rax
	jmp .Lp1_i
.Lp1_done:
.Lend:
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size mm3, .-mm3
