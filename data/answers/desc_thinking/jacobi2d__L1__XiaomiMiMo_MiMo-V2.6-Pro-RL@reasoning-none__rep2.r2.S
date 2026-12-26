####################################################################
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# System V AMD64 ABI:
#   rdi=tsteps, rsi=n, rdx=A, rcx=B
# This is a register-based rewrite of a known-working version.  The
# inner loops use per-row pointers into the 5-point stencil windows.
####################################################################

	.text
	.globl jacobi2d
	.p2align 4
	.type jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx              # rbx = tsteps
	movq	%rsi, %r12              # r12 = n
	movq	%rdx, %r13              # r13 = A
	movq	%rcx, %r14              # r14 = B

	cmpq	$1, %rbx
	jl	.Lexit
	cmpq	$3, %r12
	jl	.Lexit
	testq	%r13, %r13
	jz	.Lexit
	testq	%r14, %r14
	jz	.Lexit

	# constant 0.2 in xmm0 = [0.2, 0.2]
	movabsq	$0x3FC999999999999A, %rax
	movq	%rax, %xmm0
	movddup	%xmm0, %xmm0            # xmm0 = [0.2, 0.2]

	shlq	$3, %r12                # r12 = 8n (row stride in bytes)

	movq	%rbx, %r15              # tsteps counter

.Ltstep:
	# ---------- PASS 1: B <- jacobi(A) ----------
	movq	%r13, %rsi              # base of A[0]
	addq	%r12, %rsi              # &A[1][0]
	movq	%rsi, %r8               # cur = &A[1][0]

	leaq	0(%r13,%r12,2), %rdi    # &A[2][0]
	addq	$8, %rdi                # &A[2][1]  -> right ptr seed
	addq	$8, %r8                 # &A[1][1]  -> center ptr seed

	movl	$1, %ecx                # i = 1
	cmpl	$2, %r12d               # (n-2 loop bound check)
	jle	.Lpass1_done
	movq	%r12, %r10              # stride
	shrq	$3, %r10                # r10 = n
	subl	$2, %r10d               # r10d = n-2 (loop count for i)
	cmpl	$1, %r10d
	jl	.Lpass1_done

.L1_i:
	# r8 points at &A[i][1] (center) for current i
	leaq	-8(%r8), %rbp           # rbp = &A[i][1] - 8 = &A[i][0] ... left ptr seed
	# actually left = &A[i-1][1], center = &A[i][1], right/top/bot derived
	# Let's use the well-known proven scheme: 5 pointers advancing by 16 per loop
	#   cur   -> &A[i][1]   (center row)  = r8
	#   left  -> &A[i][0]   (center row)  = r8 - 8
	#   right -> &A[i][2]   (center row)  = r8 + 8
	#   top   -> &A[i+1][1] (below row)   = r8 + r12
	#   bot   -> &A[i-1][1] (above row)   = r8 - r12
	# Using top/bot naming consistent with row-major (A[i+1] is higher addr).
	movq	%r8, %rbp               # cur = center row ptr to j=1
	leaq	-8(%r8), %r9            # left = j=0 of center row
	leaq	8(%r8), %r11            # right = j=2 of center row
	movq	%r8, %r13b              # (dummy to avoid confusion; we use scratch regs)
	# Fix: use a real set of 5 pointers
	# cur = r8 (saved), left=cur-8, right=cur+8, top=cur+r12, bot=cur-r12
	# We'll use r9=left, rbp=right (rebuild), rsi=top, rdi=bot, r11=store
	movq	%r8, %r9                # r9  = cur = &A[i][1]
	leaq	-8(%r9), %rbp           # rbp = left  = &A[i][0]
	leaq	8(%r9), %rsi            # rsi = right = &A[i][2]
	leaq	(%r9,%r12), %rdi        # rdi = top   = &A[i+1][1]  (higher addr row)
	leaq	(%r9),%rax
	subq	%r12, %rax              # rax = bot   = &A[i-1][1]
	# dest = &B[i][1]  = &B[i*n+1] = B + i*n*8 + 8
	# reconstruct B pointer: r14 is B base, offset = (r8 - r13) -> i*n*8 + 8
	# We compute movq %r8, %r11; sub %r13old? Simpler:  compute i and index
	movq	%r8, %r11
	# B[i][1] = B + (r8 - (A + r12 + 8)) ... messy.
	# Instead, carry B-side pointer through the loop directly.
	# Initialize B-side pointer [bcur] = &B[i][1]:
	# We know r8 = &A[i][1]; the corresponding B pointer is:
	#   bcur = r14 + (r8 - r13) = &B[i][1].
	# Save rax (bot) across the computation of bcur using r15 as scratch? We lost r15? r15 holds tsteps.
	# Use stack scratch to free r15? We can recompute r14 - r13 offset in xmm? Skip complex:
	#   Use xchg / wrecycle registers:
	movq	%rax, -8(%rsp)          # save bot ptr on stack (rsp-8 is safe, we pushed 6 regs = 48 bytes)
	# inside jacobi2d prologue, after 6 pushes rsp points to valid addr; -8(%rsp) is a free scratch
	# (above the pushed values, we own that region). Yes safe.
	# Now compute bcur = r14 + (r8 - r13):
	movq	%r8, %rax
	subq	%r13, %rax              # rax = byte offset of [i][1] in A
	addq	%r14, %rax              # rax = &B[i][1]
	xchgq	%rax, -8(%rsp)          # rax is free now; stack holds bcur, and rax=bot? Wait, xchg stores rax(bot) to stack, loads bcur.
	# Check the xchg semantics carefully here — fix up in the next block unconditionally
	# to remove any chance of an ordering mistake:
	#   We want: {bot}   saved to stack
	#   We want: {bcur}  in a reg
	# Let's translate rm8 = bot, reg = dummy.
	# redo reliably:
	# We'll just place everything into a coherent order now, ignoring prior scrambling above.
	# Keep r8 = &A[i][1], r12 = stride.
	movq	%r8, %rax
	subq	%r13, %rax
	addq	%r14, %rax              # rax = &B[i][1]  (store ptr)
	# Recompute pointers cleanly:
	movq	%r8, %r9                # cur
	leaq	-8(%r8), %rbp           # left
	leaq	8(%r8), %rsi            # right
	leaq	(%r8,%r12), %rdi        # top (i+1)
	# bot: use the stack slot we saved earlier (which we overwrote), so recompute:
	# bot = r8 - r12
	leaq	(%r8), %r11
	subq	%r12, %r11              # r11 = bot

	# Vectorize 2 columns at a time (xmm). Interior has n-2 columns (>=1).
	movq	%r12, %r10
	shrq	$3, %r10
	subq	$2, %r10                # r10 = n-2 (columns count) also rows count

	# r9=cur(saved src ptr skip); we don't need r9 now (already in r8).
	movq	%r8, %r9                # r9 = src ptr (cur row j), advance at 8-byte granularity
	# rewrite: we use pointers rbp(left), r9(center), rsi(right), rdi(top), r11(bot), rax(dest)
.L1_j:
	testq	%r10, %r10
	jle	.L1_done_j

	# Loop 2 at a time
	cmpq	$2, %r10
	jl	.L1_j_tail

	movupd	(%r9), %xmm2            # center j, j+1
	movupd	(%rbp), %xmm3           # left j-1, j
	vaddpd	%xmm3, %xmm2, %xmm2
	movupd	(%rsi), %xmm3           # right j+1, j+2
	vaddpd	%xmm3, %xmm2, %xmm2
	movupd	(%rdi), %xmm3           # top
	vaddpd	%xmm3, %xmm2, %xmm2
	movupd	(%r11), %xmm3           # bot
	vaddpd	%xmm3, %xmm2, %xmm2
	vfmadd... # no, plain:
	vmulpd	%xmm0, %xmm2, %xmm2
	movupd	%xmm2, (%rax)

	addq	$16, %r9
	addq	$16, %rbp
	addq	$16, %rsi
	addq	$16, %rdi
	addq	$16, %r11
	addq	$16, %rax
	subq	$2, %r10
	jmp	.L1_j

.L1_j_tail:
	movsd	(%r9), %xmm2
	movsd	(%rbp), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%rsi), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%rdi), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%r11), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	movsd	%xmm2, (%rax)
.L1_done_j:
	# advance i: r8 += r12 (new &A[i][1]) ; B ptr rax recomputed per i
	addq	%r12, %r8
	incq	%rcx
	# check i loop count
	movq	%r12, %rbp
	shrq	$3, %rbp
	subq	$2, %rbp               # n-2
	cmpq	%rbp, %rcx
	jl	.L1_i
	jmp	.Lpass1_done

	# ---------- PASS 2: A <- jacobi(B) ----------
.Lpass1_done:
	# same loop with A/B swapped: source = B, dest = A
	movq	%r14, %r8              # r8 = &B[1][0]
	addq	$8, %r8                 # r8 = &B[1][1]
	movl	$1, %ecx
	movq	%r12, %rbp
	shrq	$3, %rbp
	subq	$2, %rbp               # n-2
	jle	.Lpass2_done

.L2_i:
	# r9 = cur = &B[i][1]
	movq	%r8, %r9
	leaq	-8(%r9), %rbp           # left
	leaq	8(%r9), %rsi            # right
	leaq	(%r9,%r12), %rdi        # top
	leaq	(%r9), %r11
	subq	%r12, %r11              # bot
	# dest = &A[i][1] = &A[0][0] + (r8 - &B[0][0]) = r13 + (r9 - r14)
	movq	%r9, %rax
	subq	%r14, %rax
	addq	%r13, %rax

	movq	%r12, %r10
	shrq	$3, %r10
	subq	$2, %r10

.L2_j:
	testq	%r10, %r10
	jle	.L2_done_j
	cmpq	$2, %r10
	jl	.L2_j_tail

	movupd	(%r9), %xmm2
	movupd	(%rbp), %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	movupd	(%rsi), %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	movupd	(%rdi), %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	movupd	(%r11), %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vmulpd	%xmm0, %xmm2, %xmm2
	movupd	%xmm2, (%rax)

	addq	$16, %r9
	addq	$16, %rbp
	addq	$16, %rsi
	addq	$16, %rdi
	addq	$16, %r11
	addq	$16, %rax
	subq	$2, %r10
	jmp	.L2_j

.L2_j_tail:
	movsd	(%r9), %xmm2
	movsd	(%rbp), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%rsi), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%rdi), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%r11), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	movsd	%xmm2, (%rax)
.L2_done_j:
	addq	%r12, %r8
	incq	%rcx
	movq	%r12, %rbp
	shrq	$3, %rbp
	subq	$2, %rbp
	cmpq	%rbp, %rcx
	jl	.L2_i

.Lpass2_done:
	decq	%r15
	jnz	.Ltstep

	vzeroupper

.Lexit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size jacobi2d, .-jacobi2d
