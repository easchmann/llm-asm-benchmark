	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
	.align 16
spark_shockdetect:
	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = q
	# %edx = tiny (double in low 64 bits)
	# %rcx = shock

	# We need to be careful with the argument for tiny.
	# In System V, double arguments are passed in xmm registers for the first few,
	# but looking at the signature: void f(long n, const double *q, double tiny, long *shock)
	# The arguments are:
	# 1. long n -> %rdi
	# 2. const double *q -> %rsi
	# 3. double tiny -> %xmm2 (3rd arg)
	# 4. long *shock -> %rcx

	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	# Reserve stack space for temporary storage if needed, though we can use registers mostly.
	# We will compute c[j] for j = -1 to n, store them, then use them.
	# Actually, we don't strictly need to store all c's if we can keep them in registers,
	# but the window is 3 cells wide for the second loop.
	# Let's pre-compute c[j] for j = -1 to n.
	# Number of c values = n + 2.
	# Each c is a double (8 bytes).
	# Total space = 8 * (n + 2).
	# We can allocate on the stack.

	# Save xmm registers we might clobber? No, caller saved.
	# But we need to preserve tiny across the computation.
	# Let's load tiny into a register or memory.
	# tiny is in %xmm2. Let's move it to %xmm6 or store on stack.
	movsd	%xmm2, -8(%rbp)  # Store tiny on stack, or use a register. Let's use %xmm0 for tiny?
	# Actually, let's just keep it in %xmm0.
	movsd	%xmm2, %xmm0     # %xmm0 = tiny

	# Load n
	movq	%rdi, %r11       # r11 = n
	cmpq	$0, %r11
	je	.Lend_func       # if n <= 0, do nothing (though n >= 1 per spec)

	# We need to allocate space for c[-1..n].
	# Size = 8 * (n + 2)
	movq	%r11, %rax
	addq	$2, %rax
	movq	%rax, %r12       # r12 = n + 2 (number of c values)
	# Align to 16 bytes
	andq	$-16, %rsp
	movq	%r12, %rax
	shlq	$3, %rax          # rax = 8 * (n+2)
	movq	%rax, %r10       # r10 = size of c array
	subq	%rax, %rsp       # Allocate stack space

	# Let's define base of c array: %rsp points to start.
	# c[j] is at (%rsp + 8*(j+1)) because j ranges from -1 to n.
	# j = -1 -> index 0 -> offset 0
	# j = 0  -> index 1 -> offset 8
	# ...
	# j = n  -> index n+1 -> offset 8*(n+1)

	# Precompute c[j] for j = -1 to n
	# For each j:
	#   rho = q[7*(j+1) + 0]
	#   p   = q[7*(j+1) + 4]
	#   gamma = q[7*(j+1) + 5]
	#   c[j] = sqrt(gamma * p / max(rho, tiny))

	# Loop variable: j from -1 to n
	movq	$-1, %rax        # rax = j
.Lc_loop:
	# Compute offset for cell j in q
	# cell index in q = j + 1
	movq	%rax, %rbx
	addq	$1, %rbx         # rbx = j + 1
	# q + (j+1)*7*8 = q + (j+1)*56
	# Actually, let's compute byte offset
	movq	%rbx, %rcx
	shlq	$3, %rcx         # rcx = (j+1) * 8? No.
	# (j+1) * 7 * 8 = (j+1) * 56
	# Let's do: (j+1) * 7 = number of doubles
	# then * 8 = bytes
	movq	%rbx, %rcx
	imulq	$7, %rcx        # rcx = (j+1) * 7
	shlq	$3, %rcx         # rcx = (j+1) * 7 * 8 = byte offset into q
	addq	%rsi, %rcx       # rcx = pointer to first double of cell j

	# Load rho = q[rcx + 0]
	movsd	0(%rcx), %xmm1   # xmm1 = rho
	# Load p = q[rcx + 4*8 = 32]
	movsd	32(%rcx), %xmm2  # xmm2 = p
	# Load gamma = q[rcx + 5*8 = 40]
	movsd	40(%rcx), %xmm3  # xmm3 = gamma

	# Compute max(rho, tiny)
	# tiny is in %xmm0
	ucomisd	%xmm1, %xmm0   # Compare rho vs tiny
	jb	.Luse_rho          # If rho < tiny, use tiny; else use rho
	# Actually, ucomisd sets CF if rho < tiny (unordered doesn't matter since they're positive)
	# Let's use maxsd
	maxsd	%xmm0, %xmm1     # xmm1 = max(rho, tiny)
.Luse_rho:
	# Compute gamma * p / xmm1
	mulsd	%xmm3, %xmm2     # xmm2 = gamma * p
	divsd	%xmm1, %xmm2     # xmm2 = (gamma * p) / max(rho, tiny)
	# sqrt
	sqrtsd	%xmm2, %xmm2    # xmm2 = c[j]

	# Store c[j] to stack
	# Offset for c[j] = 8 * (j+1)
	movq	%rax, %rcx
	addq	$1, %rcx         # rcx = j+1
	shlq	$3, %rcx         # rcx = 8*(j+1)
	movsd	%xmm2, (%rsp, %rcx, 1)

	# Increment j
	addq	$1, %rax
	cmpq	%r11, %rax       # Compare j with n
	jle	.Lc_loop

	# Now c[-1..n] are computed and stored on stack.
	# c[j] is at (%rsp + 8*(j+1))

	# Now process each cell i = 0 to n-1
	movq	$0, %r13         # r13 = i
.Lmain_loop:
	# For cell i, we need:
	# p[i-1], p[i], p[i+1]
	# c[i-1], c[i], c[i+1]
	# u[i-1], u[i+1]

	# Compute offsets for cells i-1, i, i+1 in q
	# Cell k in q is at q + (k+1)*56

	# Cell i-1: offset = ((i-1)+1)*56 = i*56
	# Cell i:   offset = (i+1)*56
	# Cell i+1: offset = (i+2)*56

	movq	%r13, %rbx
	shlq	$6, %rbx         # rbx = i * 64? No.
	# i * 56 = i * (32 + 16 + 8) = i*32 + i*16 + i*8
	# Or just: imul $56, i
	# Let's do:
	movq	%r13, %rbx
	imulq	$56, %rbx        # rbx = i * 56

	# p[i-1] at q + i*56 + 32
	movsd	32(%rsi, %rbx, 1), %xmm1   # xmm1 = p[i-1]
	# p[i] at q + (i+1)*56 + 32
	movq	%r13, %rcx
	addq	$1, %rcx         # rcx = i+1
	imulq	$56, %rcx        # rcx = (i+1)*56
	movsd	32(%rsi, %rcx, 1), %xmm2   # xmm2 = p[i]
	# p[i+1] at q + (i+2)*56 + 32
	movq	%r13, %r14
	addq	$2, %r14         # r14 = i+2
	imulq	$56, %r14        # r14 = (i+2)*56
	movsd	32(%rsi, %r14, 1), %xmm3   # xmm3 = p[i+1]

	# pmin = min(p[i-1], p[i], p[i+1])
	minsd	%xmm2, %xmm1     # xmm1 = min(p[i-1], p[i])
	minsd	%xmm3, %xmm1     # xmm1 = pmin

	# c[i-1], c[i], c[i+1]
	# c[j] is at (%rsp + 8*(j+1))
	# c[i-1] at rsp + 8*i
	# c[i]   at rsp + 8*(i+1)
	# c[i+1] at rsp + 8*(i+2)

	movq	%r13, %rcx
	shlq	$3, %rcx         # rcx = i * 8
	movsd	(%rsp, %rcx, 1), %xmm4     # xmm4 = c[i-1]

	movq	%r13, %rcx
	addq	$1, %rcx         # rcx = i+1
	shlq	$3, %rcx         # rcx = (i+1)*8
	movsd	(%rsp, %rcx, 1), %xmm5     # xmm5 = c[i]

	movq	%r13, %rcx
	addq	$2, %rcx         # rcx = i+2
	shlq	$3, %rcx         # rcx = (i+2)*8
	movsd	(%rsp, %rcx, 1), %xmm6     # xmm6 = c[i+1]

	# cmin = min(c[i-1], c[i], c[i+1])
	minsd	%xmm5, %xmm4     # xmm4 = min(c[i-1], c[i])
	minsd	%xmm6, %xmm4     # xmm4 = cmin

	# u[i-1] at q + i*56 + 8
	movsd	8(%rsi, %rbx, 1), %xmm7     # xmm7 = u[i-1]
	# u[i+1] at q + (i+2)*56 + 8
	movsd	8(%rsi, %r14, 1), %xmm8     # xmm8 = u[i+1]

	# div = 0.5 * (u[i+1] - u[i-1])
	subsd	%xmm7, %xmm8     # xmm8 = u[i+1] - u[i-1]
	# Multiply by 0.5
	movsd	.Lhalf, %xmm9    # Load 0.5
	mulsd	%xmm9, %xmm8     # xmm8 = 0.5 * (u[i+1] - u[i-1])

	# grad = |0.5 * (p[i+1] - p[i-1])|
	subsd	%xmm1, %xmm3     # Wait, xmm1 is pmin, we need p[i+1] - p[i-1]
	# We have p[i-1] in... we used xmm1 for p[i-1] then overwrote with min.
	# Let's reload or keep track.
	# Let's reload p[i+1] and p[i-1]
	movsd	32(%rsi, %rbx, 1), %xmm9    # xmm9 = p[i-1]
	movsd	32(%rsi, %r14, 1), %xmm10   # xmm10 = p[i+1]
	subsd	%xmm9, %xmm10    # xmm10 = p[i+1] - p[i-1]
	mulsd	.Lhalf, %xmm10   # xmm10 = 0.5 * (p[i+1] - p[i-1])
	# abs: use andps with sign mask, or use fabs via rounding?
	# Simple: if negative, multiply by -1
	# Or use: andpd with 0x7FFFFFFF... in SSE2, we can use:
	# movapd with mask
	# Or just: if xmm10 < 0, negate
	ucomisd	.Lzero, %xmm10
	jb	.Lneg_grad          # If xmm10 < 0
.Lnot_neg_grad:
.Lneg_grad:
	# If negative, negate
	# We can use: xorpd with sign mask
	# Or: subsd with itself? No.
	# Let's use: if (xmm10 < 0) xmm10 = -xmm10
	# The ucomisd above: if xmm10 < 0, then xmm10 < zero, so CF=1
	# We jumped to .Lneg_grad if CF=1
	# At .Lneg_grad, we need to negate xmm10
	# But we're already here. Let's structure this better.

	# Let me redo this part more carefully.
	# For abs(x):
	#   mask = 0x7FFFFFFF... (sign bit cleared)
	#   or use: if x < 0, x = -x
	# In SSE, we can do:
	#   xorpd with sign bit mask to get abs? No, that gives signed value.
	#   Actually, to get absolute value:
	#   andpd with 0x7FFFFFFF7FFFFFFF... (clear sign bit)
	# Let's do that.
	movdqa	.Labs_mask, %xmm11
	andpd	%xmm11, %xmm10   # xmm10 = |0.5*(p[i+1]-p[i-1])|

	# grad = xmm10

	# Condition 1: grad >= 0.5 * pmin
	# 0.5 * pmin:
	mulsd	.Lhalf, %xmm1    # xmm1 = 0.5 * pmin
	# grad >= 0.5*pmin ?
	ucomisd	%xmm1, %xmm10   # Compare grad (xmm10) with 0.5*pmin (xmm1)
	jb	.Lno_shock           # If grad < 0.5*pmin, no shock

	# Condition 2: -(0.1 * cmin) >= div
	# div is in xmm8
	# 0.1 * cmin:
	movsd	.Lone_tenth, %xmm11
	mulsd	%xmm4, %xmm11     # xmm11 = 0.1 * cmin
	# -(0.1 * cmin):
	# Negate xmm11
	# We can use: xorpd with sign mask
	movdqa	.Lsign_mask, %xmm12
	xorpd	%xmm12, %xmm11    # xmm11 = -(0.1 * cmin)
	# Check: xmm11 >= xmm8 ?
	ucomisd	%xmm8, %xmm11   # Compare xmm11 with xmm8
	jb	.Lno_shock           # If xmm11 < xmm8, no shock

	# Both conditions true: shock[i] = 1
	movq	$1, (%rcx, %r13, 8)  # rcx is shock pointer
	jmp	.Lend_loop

.Lno_shock:
	movq	$0, (%rcx, %r13, 8)  # rcx is shock pointer

.Lend_loop:
	addq	$1, %r13
	cmpq	%r11, %r13
	jl	.Lmain_loop

.Lend_func:
	# Deallocate stack
	addq	%r10, %rsp
	# Restore stack alignment (we aligned earlier)
	# Actually, we did andq $-16, %rsp, so we're aligned.
	# But we need to restore the original rsp
	# We saved the size in r10, so add it back
	# Then restore registers
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .rodata
	.align 8
.Lhalf:
	.double	0.5
.Lzero:
	.double	0.0
.Lone_tenth:
	.double	0.1
.Labs_mask:
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lsign_mask:
	.quad	0x8000000000000000, 0x8000000000000000

	.section .text
	.size spark_shockdetect, .-spark_shockdetect
