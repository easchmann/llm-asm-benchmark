	.text
	.globl scal
	.p2align 4
scal:
	# rcx = n
	# rdi = x
	# xmm0 = a

	# Broadcast a from xmm0 to ymm1
	# xmm0 contains a in low 64 bits, rest is garbage/zero but we only care about low 64
	# We want ymm1 = {a, a, a, a}
	
	# vmovsd xmm1, xmm0 -> xmm1 = {a, 0} (or just a in low, high unknown)
	# Actually, vmovsd only moves the low 64 bits. The high part is undefined.
	# We need to broadcast the low 64 bits to all 4 lanes of ymm1.
	
	# Strategy:
	# 1. vmovsd xmm1, xmm0  ; xmm1 low = a, high = undefined
	# 2. vinsertf128 ymm1, ymm0, xmm1, 4  ; ymm1 high 128 = xmm1, ymm1 low 128 = ymm0 (undef)
	#    But we don't want undef in low. 
	# Better:
	# 1. vmovsd xmm1, xmm0
	# 2. vshufpd xmm1, xmm1, 1  ; This broadcasts low 64 to high 64 in xmm1? 
	#    vshufpd with imm8=1 (0001): dest[0]=src1[0], dest[1]=src2[1]? 
	#    If src1=src2=xmm1, and we want {a, a}:
	#    vshufpd xmm1, xmm1, 1  ->  dest = {xmm1[0], xmm1[1]}? No.
	#    vshufpd semantics: dest[i] = src[imm8[i]]
	#    imm8=0001: 
	#      bit 1-0 (for elem 0): 01 -> select elem 1 from src1
	#      bit 3-2 (for elem 1): 00 -> select elem 0 from src2
	#    So dest[0] = xmm1[1], dest[1] = xmm1[0]. That's a swap, not a broadcast.
	#    
	#    To broadcast low double to high double in an XMM register:
	#    vshufpd xmm1, xmm1, 0   ; imm8=0000: dest[0]=src1[0], dest[1]=src2[0]. 
	#    If src1=src2=xmm1, dest = {xmm1[0], xmm1[0]} = {a, a}. Yes!
	#    So:
	#    vmovsd xmm1, xmm0
	#    vshufpd xmm1, xmm1, 0   ; xmm1 = {a, a}
	#
	# Now broadcast xmm1 ({a, a}) to ymm1 ({a, a, a, a}):
	#    vinsertf128 ymm1, ymm0, xmm1, 4  ; ymm1 high 128 = xmm1
	#    vinsertf128 ymm1, ymm1, xmm1, 0  ; ymm1 low 128 = xmm1
	#    Now ymm1 = {a, a, a, a}

	vmovsd	xmm1, xmm0
	vshufpd	xmm1, xmm1, 0
	vinsertf128	ymm1, ymm0, xmm1, 4
	vinsertf128	ymm1, ymm1, xmm1, 0

	# Main vector loop: process 4 doubles at a time
	# rcx = n
	# rdi = pointer to x

	# We need to handle the case where n < 4 carefully.
	# Loop condition: rcx >= 4

	# We'll use a simple loop with a check.
	# But we can't easily do "while rcx >= 4" in one instruction without cmp.
	# Let's set up the loop properly.

	# Check if we have at least 4 elements
	# If not, jump to tail

	# We can use a trick: subtract 4, if negative, jump to tail.
	# But we need to restore rcx if we jump.
	
	# Better: just check at the top of the loop.

	# Let's structure it as:
	#   .loop:
	#      cmp rcx, 4
	#      jl .tail
	#      vmovupd ymm2, [rdi]
	#      vmulpd ymm2, ymm2, ymm1
	#      vmovupd [rdi], ymm2
	#      add rdi, 32
	#      sub rcx, 4
	#      jmp .loop
	#   .tail:
	#      scalar loop for remaining

	# However, branching at every iteration is slightly less optimal.
	# Since n is runtime, we can't unroll much without knowing n.
	# The above is fine for correctness.

	# Let's write it with a jump back.

	cmp	rcx, 4
	jl	.Ltail

.Lmain_loop:
	vmovupd	ymm2, (%rdi)
	vmulpd	ymm2, ymm2, ymm1
	vmovupd	(%rdi), ymm2
	add	$32, %rdi
	sub	$4, %rcx
	cmp	$4, %rcx
	jge	.Lmain_loop

.Ltail:
	# Process remaining 0, 1, 2, or 3 elements
	# Use scalar loop
	cmp	$0, %rcx
	je	.Ldone

.Ltail_loop:
	vmovsd	xmm3, (%rdi)
	vmulsd	xmm3, xmm3, xmm0
	vmovsd	(%rdi), xmm3
	add	$8, %rdi
	sub	$1, %rcx
	cmp	$0, %rcx
	jne	.Ltail_loop

.Ldone:
	ret
