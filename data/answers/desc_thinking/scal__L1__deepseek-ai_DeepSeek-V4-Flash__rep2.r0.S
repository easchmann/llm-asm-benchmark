	.text
	.globl scal
	.type scal, @function

scal:
	# System V: rdi = n, rsi = a (double), rdx = x (pointer)
	# Convert n to index count, loop over elements.
	# We will process 4 doubles per iteration with AVX (ymm).
	# First, handle main vectorized loop if n >= 4.

	# Check if n < 4, jump to scalar loop.
	cmpq	$4, %rdi
	jl	.Lscalar

	# Broadcast a into all lanes of ymm0
	# We use vbroadcastsd (AVX) or vmovddup + vinsertf128, but vbroadcastsd is simpler.
	# AVX2: vbroadcastsd ymm, xmm/m64 — needs AVX2. We have AVX2 allowed.
	# We'll use vbroadcastsd with memory operand. Store a in a temp? We can use a scratch slot.
	# But we have a in xmm0? Actually a is in xmm1? Wait System V: floating point args in xmm0, xmm1, ... 
	# Arguments: long n -> rdi, double a -> xmm0, double *x -> rdx.
	# So a is in xmm0 (low 64 bits). We'll move it to a general reg? Easier: we can use vbroadcastsd from xmm0 itself? 
	# AVX2 has vbroadcastsd ymm, xmm (register form). That's available. So:
	# vbroadcastsd %xmm0, %ymm0   # ymm0 = {a,a,a,a}

	# Main loop: process 4 at a time.
	movq	%rdi, %rax
	shrq	$2, %rax               # number of 4-element chunks
	shlq	$4, %rax               # offset per 4 doubles? Actually each element 8 bytes, 4 elements = 32 bytes.
	# Better: compute end pointer.
	leaq	(%rdx,%rdi,8), %rcx    # end pointer = x + n*8
	# Align? Not required, but we can use unaligned loads. Use movupd (vmovupd) for ymm.

	# We'll do a loop:
	# rdx = current pointer
	# rcx = end pointer

	# Check if at least 4 elements remain by loop condition.

.Lloop4:
	# if current + 32 > end? but we know we have at least 4, can check by pointer compare.
	cmpq	%rcx, %rdx
	jae	.Lpost4               # if rdx >= rcx, exit

	# Load 4 doubles from [rdx] into ymm1
	vmovupd	(%rdx), %ymm1
	# Multiply by ymm0 (broadcasted a)
	vmulpd	%ymm0, %ymm1, %ymm1
	# Store back
	vmovupd	%ymm1, (%rdx)
	# Advance pointer by 32 bytes
	addq	$32, %rdx
	# Decrement chunk count? We can just compare pointer and end.
	jmp	.Lloop4

.Lpost4:
	# Now handle remaining 1-3 elements.
	# We have rdx = current pointer, rcx = end pointer.
	# Compute number of remaining = (rcx - rdx)/8
	# We'll just loop scalar.
	jmp	.Lscalar_check

.Lscalar:
	# If n < 4, we start here, with rdx = x, rcx? We need end pointer.
	leaq	(%rdx,%rdi,8), %rcx

.Lscalar_check:
	# while (rdx < rcx) { *rdx = a * (*rdx); rdx += 8; }
	cmpq	%rcx, %rdx
	jae	.Ldone
	movsd	(%rdx), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %rdx
	jmp	.Lscalar_check

.Ldone:
	# Restore ymm0? Not needed, but we should not leave YMM registers in dirty state? 
	# Not required. We can just return.
	vzeroupper            # optional but good practice to avoid SSE/AVX transition penalty.
	ret

	.size scal, .-scal
