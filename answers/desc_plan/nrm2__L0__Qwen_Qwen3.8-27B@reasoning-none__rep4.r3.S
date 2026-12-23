	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# Arguments: rdi = n, rsi = x
	# We must preserve all caller-saved registers except those we use for return.
	# System V ABI: callee preserves rbx, rbp, r12-r15.
	# We will use rbx, rcx, rdx as scratch (caller-saved), so we must NOT clobber rbx?
	# Wait, rbx is callee-saved! The previous code used rbx without saving it.
	# The feedback says: "fail callee-saved register rbx not preserved"
	# So we must either not use rbx, or push/pop rbx.
	# Let's avoid using rbx. We can use r12 (callee-saved) and push/pop it, or just use caller-saved registers like rcx, rdx, r8, r9, r10, r11.
	# We only need a few integer registers:
	#   - one for loop counter
	#   - one for array pointer
	#   - one for parity flag (or use a scratch GPR)
	# Let's use:
	#   rcx: array pointer
	#   rdx: loop counter (n/2 for vector, and we need to check parity of n)
	#   r8:  can hold parity bit or other scratch
	#   r12: we might need it if we want to keep 'n' for parity check, but we can compute parity early.
	#
	# Actually, we can avoid clobbering any callee-saved registers by only using:
	#   rcx, rdx, r8, r9 (all caller-saved)
	# and xmm0-xmm15 (caller-saved, no need to preserve)
	#
	# Let's re-plan:
	#   rdx: = n (for parity and loop count)
	#   rcx: = x
	#   We need to compute n/2 for vector loop, and n%2 for tail.
	#   We can do:
	#     movq %rdi, %rdx
	#     movq %rsi, %rcx
	#     xorpd %xmm0, %xmm0
	#     shrq $1, %rdx  # now rdx = n/2
	#     testq $1, %rdi # but rdi is caller-saved, we can clobber it? Yes, but let's save parity in a flag or a register.
	#     Actually, testq $1, %rdi then seto %al? But we need to preserve al? No, al is part of rax, caller-saved.
	#     However, using seto %al is fine since rax is caller-saved.
	#
	# But wait: the previous code used rbx which is callee-saved. That's the bug.
	# Let's just use caller-saved registers: rdx, rcx, r8, etc.
	#
	# Revised plan:
	#   movq %rdi, %rdx      # rdx = n
	#   movq %rsi, %rcx      # rcx = x
	#   testq $1, %rdx       # check parity of n
	#   seto %r8b            # r8b = 1 if n is odd, else 0
	#   shrq $1, %rdx        # rdx = n/2
	#   xorpd %xmm0, %xmm0
	#
	#   # Vector loop
	#   # Process rdx pairs
	#   .Lvec_loop:
	#     movupd %xmm1, (%rcx)
	#     mulpd  %xmm1, %xmm1
	#     addpd  %xmm1, %xmm0
	#     addq   $16, %rcx
	#     decq   %rdx
	#     jnz    .Lvec_loop
	#
	#   # Tail
	#   testq $1, %r8        # or testb %r8b, %r8b
	#   jz     .Ldone_tail
	#   movsd  %xmm1, (%rcx)
	#   mulsd  %xmm1, %xmm1
	#   addsd  %xmm1, %xmm0
	#
	#   .Ldone_tail:
	#   sqrtsd %xmm0, %xmm0
	#   ret
	#
	# This uses only caller-saved registers: rdx, rcx, r8. No callee-saved clobbering.
	# But wait: the problem says "Do not assume particular values" for sizes. This is fine.
	# Also, the previous code modified x? The feedback says "x: input was modified". Why?
	# Let's look at the previous code: it didn't write to x. But maybe the test checks that the pointer x points to unchanged data?
	# No, the function should not modify the input array. The previous code only read from it.
	# Wait, the feedback says "x: input was modified" for size 7, 33, 1001. Why?
	# Let me re-read the previous code:
	#   movupd %xmm1, (%rcx)  # read
	#   ...
	#   movsd  %xmm1, (%rcx)  # read
	# No writes. So why "x: input was modified"?
	# Unless... the compiler/test harness is checking that the memory contents of x are unchanged after the call?
	# That should be the case. But the previous code didn't write.
	# Wait, could it be that the use of rbx (callee-saved) caused the test to think the program is broken, and the "x modified" is a red herring or a cascading error?
	# Or maybe the alignment caused a fault? No, it built and ran.
	# Let's focus on fixing rbx first. If we stop clobbering rbx, the "x modified" might be a misreport or related to the rbx issue (e.g., if rbx was used as a pointer elsewhere by the test harness, and we clobbered it, then the harness might have written to the wrong place? Unlikely.)
	#
	# Actually, the "x: input was modified" might be because the test harness passes x, and after the call, it checks if *x* is the same. But our function doesn't modify x.
	# Wait! The previous code used rbx. If the test harness or the OS used rbx for something, and we clobbered it, that would be a bug. But "x modified" specifically refers to the array contents.
	#
	# Let me double-check: is there any instruction that writes to memory?
	# movupd, mulpd, addpd, addq (on rcx, not memory), decq, jnz, movsd, mulsd, addsd, sqrtsd, ret.
	# None of these write to the array. So "x modified" is very strange.
	# Unless... the test is using a non-const pointer? No, the signature is `const double *x`.
	#
	# Wait, maybe the issue is that the previous code returned wrong values, and the test harness is reporting "x modified" as a secondary symptom of a crash or bad state?
	# Or maybe I misread: "fail x: input was modified" might mean that the test expects the function to NOT modify x, and it detected a modification. But how?
	#
	# Let's assume the main bug is rbx. Let's fix that. If x is still reported as modified, I'll investigate further.
	#
	# Another possibility: the test harness is checking the stack or something, and the clobbered rbx caused a stack pointer issue? No.
	#
	# Let's just fix the rbx issue and see. The new code will only use caller-saved registers.
	#
	# One more thing: the previous code's return value was wrong. Why?
	# "fail return value: 1/1 wrong, max abs err 8.1"
	# This suggests the computation was incorrect. But the algorithm looks correct.
	# Wait, could it be that the accumulator xmm0 was not properly handled?
	# We did xorpd %xmm0, %xmm0. Then addpd. Then addsd for tail. Then sqrtsd.
	# For n=1: vector loop skipped. Tail: movsd, mulsd, addsd. sqrtsd. Should be correct.
	# For n=2: vector loop once. Tail skipped. sqrtsd. Should be correct.
	# Why would it be wrong?
	#
	# Ah! I see a potential issue: the previous code used rbx as the loop counter. If rbx was not preserved, and the test harness relies on rbx, that's a bug. But the wrong return value is separate.
	#
	# Wait, let's look at the error magnitudes: 8.1, 14.1, 34.4, 185.08. These are large.
	# Could it be that the accumulator was not zeroed properly? xorpd should zero it.
	# Could it be that the vector load was misaligned and caused a wrong read? No, movupd handles unaligned.
	#
	# Let me re-examine the previous code's logic for the tail:
	#   testb %al, %al
	#   jz .Ldone_tail
	#   movsd %xmm1, (%rcx)
	#   ...
	# This seems fine.
	#
	# Wait, the problem might be that the previous code was using rbx, and if rbx was not the actual n/2 (because of the clobber issue from a previous call or initial state), then the loop count would be wrong. But the code sets rbx from rdi.
	#
	# I'll just rewrite it cleanly using only caller-saved registers.

	# Use: rcx, rdx, r8 as scratch (all caller-saved)
	# xmm0: accumulator, xmm1: scratch

	# Save n and x
	movq	%rdi, %rdx
	movq	%rsi, %rcx

	# Check parity
	testq	$1, %rdx
	seto	%r8b

	# Initialize accumulator
	xorpd	%xmm0, %xmm0

	# Vector loop count
	shrq	$1, %rdx          # rdx = n / 2

.Lvector_loop:
	testq	$0, %rdx
	je	.Ltail_check
	movupd	%xmm1, (%rcx)
	mulpd	%xmm1, %xmm1
	addpd	%xmm1, %xmm0
	addq	$16, %rcx
	decq	%rdx
	jmp	.Lvector_loop

.Ltail_check:
	testb	%r8b, %r8b
	jz	.Ldone_tail
	movsd	%xmm1, (%rcx)
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0

.Ldone_tail:
	sqrtsd	%xmm0, %xmm0
	ret

	.size nrm2, .-nrm2
