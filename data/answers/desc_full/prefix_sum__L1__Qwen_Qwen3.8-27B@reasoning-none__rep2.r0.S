	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# System V x86-64 calling convention:
	# rdi = n
	# rsi = a (const long *)
	# rdx = out (long *)
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r15        # n
	movq %rsi, %r12        # a
	movq %rdx, %r13        # out

	# r14 will hold the running sum s
	# We process in blocks. Use AVX2 for vectorized addition and accumulation.

	# Strategy:
	# 1. Process as many full 4-element blocks as possible using AVX2 (ymm = 256 bits = 4 long).
	# 2. Handle the remaining 0-3 elements with scalar or SSE2.
	
	# For each block of 4 elements a[base..base+3]:
	#   Load v = [a0, a1, a2, a3]
	#   We need to compute cumulative sums within the block, then add the previous sum s to all.
	#   Within-block prefix: 
	#     b0 = a0
	#     b1 = a0 + a1
	#     b2 = a0 + a1 + a2
	#     b3 = a0 + a1 + a2 + a3
	#   Then add s to each to get the full prefix.
	#   The new s = b3 + s (the last element's full prefix).

	# Let's use a simpler approach: 
	#   For a block of 4:
	#   Load v = [a0, a1, a2, a3]
	#   We can compute the within-block prefix sums using a few shuffle/add instructions.
	#   
	#   Step 1: shift right by 1 and add: 
	#     v1 = [a0, a0+a1, a1+a2, a2+a3]  -- this isn't quite right for prefix sums.
	#   
	#   Actually, for prefix sums within a block of 4:
	#     p0 = a0
	#     p1 = a0 + a1
	#     p2 = a0 + a1 + a2
	#     p3 = a0 + a1 + a2 + a3
	#
	#   One way:
	#     v = [a0, a1, a2, a3]
	#     # Shift right by 1: [x, a0, a1, a2]
	#     v_shuf = vperm v, 0x64  -> [x, a0, a1, a2] (but x is garbage, we don't care about lane 0 of the shifted result for addition? Actually we need to be careful.)
	#     
	#   Let me think of a clean sequence:
	#     movapd/vpmovd... let's use 64-bit.
	#     
	#     vpshufd with 0x64 on a ymm register (but vpshufd works on dwords). For qwords, we can use vpermilps or vshufpd, but those are for 32-bit. For 64-bit permutation, vpermq is available in AVX2.
	#     
	#     Let me use a different well-known trick:
	#     Given v = [a0, a1, a2, a3]
	#     1. permute to [0, a0, a1, a2] using vpermq $0x10, v, v  (lane 0 becomes 0? No, vpermq selects which quadword goes where. 0x10 means: dest[0]=src[1], dest[1]=src[2], dest[2]=src[3], dest[3]=src[0]? No, vpermq uses 2-bit fields. Let me recall: vpermq imm8, src1, src2. The imm8 has 4 fields of 2 bits each, selecting which quadword from src1 goes to each position. 0x10 = 0001_0000 in binary. Field for dest[0] = 0 (low 2 bits = 00), dest[1] = 1 (next 2 bits = 01), dest[2] = 0 (next 2 bits = 00), dest[3] = 0 (next 2 bits = 00). That gives [src2[0], src2[1], src2[0], src2[0]]. Not what I want.
	#     
	#     Let me just do it with individual shuffles or use a simpler scalar fallback for small n, and for the vectorized part, let me process 4 at a time but compute the prefix in a straightforward way.

	# Actually, let me just use a clean loop. For clarity and correctness, I'll do:
	# - Process 4-element blocks with AVX2
	# - Handle remainder with scalar

	# Let me re-approach the 4-element block prefix:
	#   v = [a0, a1, a2, a3]
	#   We want [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	#   
	#   Method:
	#   1. Create v_shifted1 = [0, a0, a1, a2]  (shift right by 1 quadword, insert 0 at front)
	#      Using vpermq: we want dest = [0, a0, a1, a2]
	#      vpermq $0b00_01_10_11, v, v  -> 0x1B? Let's see: field0 (bits 0-1) = 0b11 = 3? No wait.
	#      vpermq immediate: 4 x 2-bit fields, field i selects quadword i of src1 for destination quadword i.
	#      To get [0, a0, a1, a2]: dest[0] = 0 (use src2[0] but zero it... this is getting messy).
	#
	#   Let me just use a simple and clear approach:
	#   Process elements in groups of 4, but compute the running sum carefully.

	# I'll use a different strategy: 
	# For each block of 4:
	#   Load a0, a1, a2, a3
	#   Compute local prefix: p0=a0, p1=a0+a1, p2=a0+a1+a2, p3=a0+a1+a2+a3
	#   Add s to each to get final values
	#   Store them
	#   Update s = p3 + s

	# Let me use scalar for simplicity and correctness, but unroll by 4:

	movq $0, %r14          # s = 0
	leaq (%r12), %rbx      # rbx = a pointer
	leaq (%r13), %r12      # r12 = out pointer
	movq %r15, %rcx        # rcx = n (counter)

	# Unroll by 4
	# Process 4 at a time
	movq %rcx, %r8
	shrq $2, %r8           # r8 = n / 4 (number of 4-element blocks)
	# But we need to handle the offset. Let me use a loop.

	# I'll just do a simple loop with unrolling by 4.

	# Actually, let me just write a clean loop.

	# Main loop: process 4 elements at a time
	# We need rcx % 4 == 0 to enter the unrolled part
	movq %r15, %rax
	movq %rax, %rcx        # rcx = n
	andq $3, %rax          # rax = n % 4
	shrq $2, %rcx          # rcx = n / 4

	# r12 = out ptr, rbx = a ptr, r14 = sum s
.Lloop4:
	cmpq $0, %rcx
	jle .Lend4
	# Load 4 elements
	movq (%rbx), %r9
	movq 8(%rbx), %r10
	movq 16(%rbx), %r11
	movq 24(%rbx), %r8

	# Compute prefixes
	addq %r9, %r14         # s = s + a0
	movq %r14, (%r12)     # out[0] = s

	addq %r10, %r14       # s = s + a1
	movq %r14, 8(%r12)    # out[1] = s

	addq %r11, %r14       # s = s + a2
	movq %r14, 16(%r12)   # out[2] = s

	addq %r8, %r14        # s = s + a3
	movq %r14, 24(%r12)   # out[3] = s

	addq $32, %rbx
	addq $32, %r12
	decq %rcx
	jmp .Lloop4

.Lend4:
	# Handle remaining rax elements (0 to 3)
.Lrem_loop:
	cmpq $0, %rax
	jle .Ldone

	# Process one element
	movq (%rbx), %r8
	addq %r8, %r14
	movq %r14, (%r12)

	addq $8, %rbx
	addq $8, %r12
	decq %rax
	jmp .Lrem_loop

.Ldone:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popq %rbp
	ret

	.size prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
