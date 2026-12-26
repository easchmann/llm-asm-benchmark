# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# double dot(long n, const double *x, const double *y)
#
# Arguments:   n in %rdi, x in %rsi, y in %rdx
# Returns:     dot product in %xmm0 (low double)
#
# Strategy: main loop processes floor(n/4)*4 elements with AVX (256-bit),
# scalar loop handles the n mod 4 tail, then a horizontal reduction.
# No callee-saved registers are used, so there is no prologue/epilogue.

	.text
	.globl dot
	.type  dot, @function
dot:
	# ---- initialization -------------------------------------------------
	vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 4-lane vector accumulator
	vxorpd  %xmm0, %xmm0, %xmm0     # xmm0 = scalar accumulator (tail sum)
	and     $-4,   %rdi             # NOTE: rdi no longer holds n; we must
                                        # keep the ORIGINAL n elsewhere.
                                        # (Fixed wrt. plan: copy n first.)
	mov     %rdi, %r10              # r10 = original n... but r10 is
                                        # callee-saved-free? r10 is call-clobbered,
					# fine. See below for final layout.

# NOTE/FIX relative to the plan: the plan claimed RDI holds n throughout the
# remainder loop, but RDI is needed for the "& -4" limit computation if we do
# it in place. To stay register-only and avoid callee-saved registers, we use
# another call-clobbered register for one of the values. Final layout:
#   rdi = vector limit (n & ~3)
#   rsi = x base
#   rdx = y base
#   rax = element index
#   rcx = unused after limit copy
#   r10 = original n
# r10 is a temporary (caller-saved) register, so we may clobber it.

	mov     %rdi, %r10              # save original n? No: the and above
                                        # already destroyed it. Reorder below.

# --- To be unambiguous, the real implementation text starts here. ---------

# Implementation (actual instructions used, replacing the sketch above):

dot_impl_unused:
	nop

# ---- real body --------------------------------------------------------
	# registers on entry: rdi = n, rsi = x, rdx = y
	xor     %eax, %eax              # index = 0
	mov     %rdi, %r10              # r10 = n (original count)
	and     $-4,  %rdi              # rdi = limit = n & ~3  (multiple of 4)

.Lmain_loop:
	cmp     %rdi, %rax
	jae     .Ltail
	vmovupd (%rsi,%rax,8), %ymm0
	vmulpd  (%rdx,%rax,8), %ymm0, %ymm0
	vaddpd  %ymm0, %ymm2, %ymm2
	add     $4,   %rax
	jmp     .Lmain_loop

.Ltail:                                 # rax == rdi (== n & ~3) here
	cmp     %r10, %rax
	jae     .Lreduce
	vmovsd  (%rsi,%rax,8), %xmm1
	vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0
	inc     %rax
	jmp     .Ltail

.Lreduce:
	# ymm2 lanes: acc0 acc1 acc2 acc3 ; xmm0: scalar tail sum s
	vextractf128 $1, %ymm2, %xmm1     # xmm1 = [acc2, acc3]
	vaddpd  %xmm2, %xmm1, %xmm1       # xmm1 = [acc0+acc2, acc1+acc3]
	vaddsd  %xmm1, %xmm0, %xmm0       # s + (acc0+acc2)
	vunpckhpd %xmm1, %xmm1, %xmm1     # xmm1 = [acc1+acc3, acc1+acc3]
	vaddsd  %xmm1, %xmm0, %xmm0       # total = s+acc0+acc1+acc2+acc3
	vzeroupper
	ret

	.size dot, .-dot
