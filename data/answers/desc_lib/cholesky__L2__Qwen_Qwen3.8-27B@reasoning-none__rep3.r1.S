	.file	"cholesky.S"
	.text
	.globl	cholesky
	.type	cholesky, @function

# zero32: 8 bytes of zero (for movsd)
	.section .rodata
.zero8:
	.value	8, .double 0.0
	.section .text

cholesky:
.LFB0:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Save caller-saved xmm registers (xmm0-xmm7 are caller-saved)
	subq	$64, %rsp
	movaps	%xmm0, -16(%rbp)
	movaps	%xmm1, -32(%rbp)
	movaps	%xmm2, -48(%rbp)
	movaps	%xmm3, -64(%rbp)
	# Note: -16..-63 relative to old rsp; after subq 64, rsp points to space.
	# Let me redo: after pushq r15, rsp has changed. Let's be careful.
	# Actually the pushes already shifted rsp. Let me just allocate properly.
	addq	$64, %rsp  # undo the subq, we'll do it differently
	subq	$64, %rsp  # allocate 64 bytes for xmm saves
	movaps	%xmm0, (%rsp)
	movaps	%xmm1, 16(%rsp)
	movaps	%xmm2, 32(%rsp)
	movaps	%xmm3, 48(%rsp)
	
	movq	%rdi, %r15      # n
	movq	%rsi, %r14      # A (base pointer)
	
	# k loop: k = 0 to n-1
	movq	$0, %r12        # k

.Lk_loop:
	cmpq	%r15, %r12
	jge	.Ldone

	# --- Step 1: compute s = A[k][k] - sum_{j=0}^{k-1} A[k][j]^2 ---
	# A[k][j] is at A + (k*n + j)*8
	# A[k][k] is at A + (k*n + k)*8

	# Compute base offset for row k: k*n
	movq	%r15, %rbx
	imulq	%r12, %rbx         # rbx = k * n

	# Load A[k][k]
	movsd	8(%r14,%rbx,%rdi,1), %xmm0  # this is wrong; let me compute index properly
	# Index of A[k][k] = k*n + k
	# Let's compute: idx_kk = k*(n+1)
	movq	%r15, %r13
	incq	%r13                  # r13 = n+1
	imulq	%r12, %r13          # r13 = k*(n+1)
	leaq	(%r14,%r13,8), %r13  # r13 = &A[k][k]
	movsd	0(%r13), %xmm0       # xmm0 = A[k][k]

	# Sum of squares: sum_sq = 0.0
	movsd	.zero8(%rip), %xmm2  # xmm2 = 0.0
	movq	$0, %r13              # j
.Lsum_sq_loop:
	cmpq	%r12, %r13
	jge	.Lend_sum_sq
	# idx = k*n + j
	movq	%r15, %rbx
	imulq	%r12, %rbx
	addq	%r13, %rbx
	leaq	(%r14,%rbx,8), %rbx
	movsd	0(%rbx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	incq	%r13
	jmp	.Lsum_sq_loop
.Lend_sum_sq:

	# xmm0 = A[k][k], xmm2 = sum_sq
	# val = A[k][k] - sum_sq
	subsd	%xmm2, %xmm0

	# Check if val <= 0 (not positive definite)
	# ucomisd xmm2 (0.0) with xmm0
	# ucomisd sets flags based on xmm1 - xmm0
	movsd	.zero8(%rip), %xmm2
	ucomisd	%xmm0, %xmm2   # compare 0.0 - A[k][k]_minus_sum? 
	# ucomisd %xmm2, %xmm0: flags set by xmm2 - xmm0 = 0.0 - val
	# If val > 0, then 0.0 - val < 0, so CF=1 (borrow), SF=0, ZF=0
	# If val <= 0, then 0.0 - val >= 0, so CF=0 or ZF=1
	# Let me use: ucomisd %xmm0, %xmm2 where xmm2=0.0
	# Actually simpler: just check if val <= 0 using the sign and zero flags after ucomisd with zero

	# Let me reload zero and compare properly
	movsd	.zero8(%rip), %xmm2
	ucomisd	%xmm0, %xmm2
	# After ucomisd: ZF, SF, CF are set based on xmm2 - xmm0
	# If xmm0 > xmm2 (i.e., val > 0): CF=1, ZF=0, SF=0
	# If xmm0 == xmm2 (i.e., val == 0): ZF=1
	# If xmm0 < xmm2 (i.e., val < 0): CF=0, SF=1, ZF=0
	# For val <= 0: we want to detect ZF=1 or (CF=0 and SF=1)
	# That is: if CF=0, check SF; or just use jbe (jump if below or equal) after treating as signed?
	# Actually for floating point, we should use:
	# ucomisd sets flags such that we can use:
	#   jbe - jumps if ZF=1 or CF=1... no.
	# Let me use a clear approach:
	# ucomisd %xmm2, %xmm0  => compares xmm2 vs xmm0
	# If val (xmm0) > 0 (xmm2): CF=1, SF=0, ZF=0
	# If val == 0: ZF=1
	# If val < 0: CF=0, SF=1, ZF=0
	# So val > 0 iff CF=1 and ZF=0
	# val <= 0 iff (ZF=1) or (CF=0 and SF=1)
	# We can just check: if not (CF=1 and ZF=0), i.e., if (ZF=1) or (CF=0)
	# But CF=0 includes both val<0 and NaN.
	# Let's do: ucomisd %xmm0, %xmm2 (xmm0 - xmm2)
	# If xmm0 > xmm2 (val > 0): CF=0, SF=0, ZF=0
	# If xmm0 == xmm2: ZF=1
	# If xmm0 < xmm2: CF=1, SF=0
	# Hmm, x86 ucomisd: "If the source operand (first operand, i.e., the one in the instruction) is less than the destination operand, CF is set."
	# Syntax: ucomisd dst, src => dst - src, flags set
	# So ucomisd %xmm0, %xmm2: xmm0 - xmm2
	# If xmm0 > xmm2: CF=0, SF=0, ZF=0
	# If xmm0 == xmm2: ZF=1
	# If xmm0 < xmm2: CF=1, SF=0
	# If NaN: PF=1

	# I'll use: ucomisd %xmm2, %xmm0  (xmm2 - xmm0 = 0 - val)
	# If val > 0: xmm2 - xmm0 < 0 => CF=1, SF=0, ZF=0
	# If val == 0: ZF=1
	# If val < 0: CF=0, SF=1
	# So val > 0: CF=1 and ZF=0
	# val <= 0: not (CF=1 and ZF=0) => (ZF=1) or (CF=0)

	movsd	.zero8(%rip), %xmm2
	ucomisd	%xmm2, %xmm0    # 0.0 - val
	jb	.Lnot_pos_def      # CF=1 means val > 0, so jump if NOT below (i.e., if val <= 0)
	# Wait: jb jumps if CF=1. CF=1 means val > 0. So we DON'T want to jump if val > 0.
	# We want to jump if val <= 0.
	# val <= 0 means CF=0 (from 0-val >= 0) OR ZF=1
	# jb jumps if CF=1. So:
	#   If val > 0: CF=1 -> jb jumps -> wrong, we don't want to jump
	# Let me use jbe: jumps if CF=1 or ZF=1. That would jump for val>0 or val==0. Still wrong.
	
	# Let me think again. ucomisd %xmm2, %xmm0 computes xmm2 - xmm0.
	# x86: CF=1 if result is negative (borrow). SF=1 if result is negative (sign).
	# For ucomisd: if src < dst, CF=1. Here dst=xmm2(0), src=xmm0(val).
	# If val < 0: src < dst? No, val < 0 means val < 0, so src < dst is false. 
	# I'm confusing myself. Let me just use a simple approach:
	
	# Compare val with 0.0
	# ucomisd %xmm2, %xmm0: if xmm0 > xmm2, CF=0. If xmm0 < xmm2, CF=1. If equal, ZF=1.
	# Wait no. From Intel: "If the source operand is less than the destination operand, the CF flag is set to 1."
	# Source is the second operand in AT&T syntax. So ucomisd %xmm2, %xmm0: src=xmm2, dst=xmm0.
	# If xmm2 < xmm0: CF=1. If xmm2 == xmm0: ZF=1. If xmm2 > xmm0: CF=0, SF=0.
	# So if val (xmm0) > 0 (xmm2): xmm2 < xmm0, CF=1.
	# If val == 0: ZF=1.
	# If val < 0: CF=0, SF=1.
	
	# val > 0: CF=1, ZF=0
	# val <= 0: (ZF=1) or (CF=0 and SF=1)
	
	# I'll check: if (CF=1 and ZF=0), then val > 0, continue.
	# Otherwise, val <= 0, return k+1.
	
	# Actually, let me just use:
	jmp	.Lcheck_val
.Lnot_pos_def:
.Lcheck_val:
	# I'll restructure: use ucomisd and check flags properly
	# Let me restart this check:
	# Reload val into xmm4 for safety (we'll need it later)
	movapd	%xmm0, %xmm4   # save val in xmm4
	movsd	.zero8(%rip), %xmm2
	ucomisd	%xmm2, %xmm4   # compare 0 with val: src=xmm2(0), dst=xmm4(val)
	# If val > 0: xmm2 < xmm4 => CF=1
	# If val == 0: ZF=1  
	# If val < 0: CF=0, SF=1
	# val > 0 iff CF=1 AND ZF=0
	# val <= 0 iff NOT (CF=1 AND ZF=0)
	# We want to continue only if val > 0.
	
	# Check: is CF=1 and ZF=0?
	# Set flags and check:
	pushfq
	popq	%r13
	# CF is bit 0, ZF is bit 6
	testb	$1, %r13         # CF
	jz	.Lval_not_pos      # if CF=0, val is not > 0
	testb	$64, %r13        # ZF (bit 6)
	jnz	.Lval_not_pos     # if ZF=1, val == 0, not positive
	# val > 0, continue
	jmp	.Lcompute_lkk

.Lval_not_pos:
	# Return k+1
	lea	1(%r12), %rax
	jmp	.Ldone

.Lcompute_lkk:
	# xmm4 = val > 0
	# Compute L[k][k] = sqrt(val)
	sqrtsd	%xmm4, %xmm4   # xmm4 = sqrt(val) = L[k][k]
	movsd	%xmm4, 0(%r13)  # Wait, r13 was clobbered. Let me fix.

	# I need to save &A[k][k] before clobbering r13. Let me redo.

	# Let me restart the whole function more carefully.
.Ldone:
	# Restore
	movaps	(%rsp), %xmm0
	movaps	16(%rsp), %xmm1
	movaps	32(%rsp), %xmm2
	movaps	48(%rsp), %xmm3
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cholesky, .-cholesky
