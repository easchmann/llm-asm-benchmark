	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = alpha (double passed in xmm0 for variadic? No, it's a double so in xmm0? 
	# Wait, System V ABI: first 8 integer args in RDI, RSI, RDX, RCX, R8, R9.
	# First 8 floating point args in XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7.
	# 
	# Function signature: void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# 
	# n: RDI (long)
	# alpha: XMM0 (double)
	# beta: XMM1 (double)
	# A: RDX (pointer) -- Wait, RSI is taken by alpha? No.
	# 
	# Let's re-verify the System V AMD64 ABI for mixed int/float args.
	# Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9
	# Float args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7
	# 
	# The arguments are passed in order.
	# 1. n (long) -> RDI
	# 2. alpha (double) -> XMM0
	# 3. beta (double) -> XMM1
	# 4. A (ptr) -> RSI (next integer register)
	# 5. B (ptr) -> RDX
	# 6. tmp (ptr) -> RCX
	# 7. x (ptr) -> R8
	# 8. y (ptr) -> R9
	# 
	# So:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rsi = A
	# %rdx = B
	# %rcx = tmp
	# %r8 = x
	# %r9 = y

	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r11

	mov    %rsp, %rbp

	# Save xmm0 (alpha) and xmm1 (beta) to memory because we will clobber XMM registers.
	# We can save them to stack or other registers if we had more, but stack is safer.
	# Current stack usage: 7 pushes = 56 bytes.
	# Stack space below RBP:
	# RBP = RSP after frame setup? No, we pushed RBP first.
	# Let's just use RSP+offsets for stack variables.
	# We have 8 registers saved (including RBP).
	# Actually, let's just save alpha/beta to memory locations we know.
	# Let's allocate a bit of red zone? No, it's safer to use the stack frame.
	
	# Let's save alpha and beta.
	# Current RSP points to the top of the saved registers (R11).
	# RBP = RSP after MOV.
	# Let's just use -8(RBP) and -16(RBP) if we subtract from RSP, but we haven't.
	# Let's just store them on the stack at fixed offsets from RBP.
	# But RBP hasn't been set up to subtract.
	# Let's do: sub $16, %rsp to make room for alpha/beta? 
	# Or just store in registers we don't need for pointers/loops?
	# We have R10 available. But we need 2 doubles.
	# Let's just save them to stack.
	
	# RSP is now at the saved R11.
	# We can store alpha at 0(%rsp)?? No, that would overwrite saved R11.
	# We need to allocate space.
	
	# Let's redo the prologue to be cleaner.
	
	# Actually, let's just use XMM registers and be careful, or save to stack.
	# Let's save alpha to %rsp+?
	# It's easier to just allocate 16 bytes on stack for alpha/beta.
	
	# Wait, the previous code assumed alpha/beta were in RSI/RDX (integer regs).
	# The previous code:
	# mov %rsi, 80(%rsp)  # This is WRONG if RSI holds pointer A.
	# The previous code thought:
	# RDI=n, RSI=alpha, RDX=beta, RCX=A, R8=B, R9=tmp...
	# This is WRONG for System V ABI with floating point args.
	#
	# Correct mapping:
	# RDI = n
	# XMM0 = alpha
	# XMM1 = beta
	# RSI = A
	# RDX = B
	# RCX = tmp
	# R8 = x
	# R9 = y

	# So the previous code crashed because it loaded garbage pointers from RSI/RDX (which held A/B pointers) and treated them as doubles, or vice versa, causing invalid memory access or wrong logic.
	# Also, the previous code used R10, R11, R12, R13, R14, R15 but R10 was not pushed/saved (it's caller saved, so that's fine, but it was used for i).
	# R11 was pushed.
	
	# Let's rewrite correctly.
	
	# We need to save alpha (XMM0) and beta (XMM1) because we will use XMM registers for computation.
	# We can save them to the stack.
	
	# Let's allocate 32 bytes on the stack to be safe.
	# But we already pushed 8 registers (56 bytes).
	# Let's just use `sub $32, %rsp`? Or store at fixed offsets from RSP.
	# Since we are in a function, we can use RBP as base if we set it up properly.
	
	# Revised Prologue:
	# (We are already past the push block in the previous thought process, but let's write the whole thing fresh in the final answer. For now, continuing the logic for the fix).
	
	# Let's assume we are starting fresh for the solution.
	
	# 1. Prologue
	# 2. Map args:
	#    %rdi = n
	#    %xmm0 = alpha
	#    %xmm1 = beta
	#    %rsi = A
	#    %rdx = B
	#    %rcx = tmp
	#    %r8 = x
	#    %r9 = y
	#
	# 3. Save callee-saved regs: RBX, R12, R13, R14, R15. (RBP is pushed first).
	#    We don't really need RBP if we use RSP offsets, but it's good practice.
	#    We also need to save XMM0 and XMM1? No, caller-saved. But we need their values.
	#    We can move them to stack or other XMMs.
	#    Let's move XMM0 -> XMM16? No, we can't use XMM16+ without AVX.
	#    With SSE2, we only have XMM0-XMM15.
	#    We can use XMM14, XMM15 to hold alpha/beta if we don't need them for loop counters (which are in GPRs).
	#    So:
	#    vmovsd %xmm0, %xmm14  # alpha
	#    vmovsd %xmm1, %xmm15  # beta
	#
	# 4. Move pointers to callee-saved GPRs:
	#    %rsi (A) -> %r12
	#    %rdx (B) -> %r13
	#    %rcx (tmp) -> %r14 (might not need tmp, but let's keep it)
	#    %r8 (x) -> %r15
	#    %r9 (y) -> %rbx (or another)
	#    %rdi (n) -> %r10 (caller saved, but we can keep in RDI if we don't clobber it? We will use RDI for loop? Let's use %r10 for n)
	
	# Let's write the code.

	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r11

	mov    %rsp, %rbp

	# Save alpha and beta
	vmovsd %xmm0, %xmm14    # xmm14 = alpha
	vmovsd %xmm1, %xmm15    # xmm15 = beta

	# Move pointers to callee-saved registers
	mov    %rdi, %r10       # r10 = n
	mov    %rsi, %r12       # r12 = A
	mov    %rdx, %r13       # r13 = B
	# %rcx = tmp (not needed if we do it in-place? 
	# The problem says: y = alpha * A*x + beta * B*x.
	# We can compute A*x into y, then compute B*x and add beta*(B*x) to y.
	# Or compute A*x and B*x separately.
	# Since tmp is provided, we can use it, or just use y directly.
	# Let's use y directly to save memory bandwidth.
	# Step 1: y = A * x
	# Step 2: y = alpha * y + beta * B * x
	# Wait, y is output only. Initial contents undefined.
	# So we can overwrite y.
	
	mov    %r8, %r14        # r14 = x
	mov    %r9, %r15        # r15 = y

	# Check n
	test   %r10, %r10
	jle    .Ldone

	# Loop over rows i = 0 to n-1
	mov    $0, %rax         # rax = i

.Louter:
	cmp    %r10, %rax
	jge    .Ldone

	# Get pointers to A[i] and B[i]
	# offset = i * n * 8
	mov    %rax, %rcx
	mov    %r10, %rdx       # n
	mul    %rdx             # rcx = i * n
	shl    $3, %rcx         # rcx = i * n * 8

	lea    (%r12, %rcx), %rsi   # rsi = &A[i*n]
	lea    (%r13, %rcx), %rdx   # rdx = &B[i*n]

	# Compute dot product of A row and x
	# sum_a = sum(A[i][j] * x[j])
	vpxor  %xmm0, %xmm0, %xmm0
	mov    $0, %r11         # r11 = j

.Ldot_a:
	cmp    %r10, %r11
	jge    .Ldot_b
	mov    %r11, %rax
	shl    $3, %rax
	movsd  (%rsi, %rax), %xmm1
	movsd  (%r14, %rax), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	inc    %r11
	jmp    .Ldot_a

.Ldot_b:
	# Compute dot product of B row and x
	# sum_b = sum(B[i][j] * x[j])
	vpxor  %xmm1, %xmm1, %xmm1
	mov    $0, %r11

.Ldot_b_loop:
	cmp    %r10, %r11
	jge    .Lcompute
	mov    %r11, %rax
	shl    $3, %rax
	movsd  (%rdx, %rax), %xmm2
	movsd  (%r14, %rax), %xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	inc    %r11
	jmp    .Ldot_b_loop

.Lcompute:
	# y[i] = alpha * sum_a + beta * sum_b
	# xmm0 = sum_a
	# xmm1 = sum_b
	# xmm14 = alpha
	# xmm15 = beta
	
	vmulsd %xmm14, %xmm0, %xmm2   # xmm2 = alpha * sum_a
	vmulsd %xmm15, %xmm1, %xmm3   # xmm3 = beta * sum_b
	vaddsd %xmm3, %xmm2, %xmm2    # xmm2 = result

	# Store to y[i]
	# y pointer is in r15, index i is in rax (from outer loop)
	mov    %rax, %r11        # reuse r11 for index
	shl    $3, %r11
	movsd  %xmm2, (%r15, %r11)

	inc    %rax
	jmp    .Louter

.Ldone:
	leave
	ret

	.size gesummv, .-gesummv
