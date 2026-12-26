	.text
	.globl prefix_sum

prefix_sum:
	# rdi = n, rsi = a, rdx = out
	# All inputs are in caller-saved registers; we may clobber them freely.

	mov     r8, rdi             # r8 = n (for main loop count)
	# rsi = a pointer, rdx = out pointer (will be advanced)

	# Split: main loop processes multiples of 4, tail handles the rest
	and     r8, ~3              # r8 = (n / 4) * 4
	mov     rcx, rdi
	sub     rcx, r8             # rcx = n % 4  (tail element count)

	xor     rax, rax            # carry = 0

	test    r8, r8
	jz      .Ltail

.Lmain_loop:
	# Load 4 elements
	vmovdqu ymm1, [rsi]

	# Compute inclusive prefix sum within the 4-lane vector:
	#   [a0, a1, a2, a3]
	#   -> [a0, a0+a1, a1+a2, a2+a3]       (shift 1 lane, add)
	#   -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]  (shift 2 lanes, add)
	vpsrldq ymm2, ymm1, 8       # [_, a0, a1, a2]
	vpaddq  ymm1, ymm1, ymm2    # [a0, a0+a1, a1+a2, a2+a3]
	vpsrldq ymm2, ymm1, 16      # [_, _, a0, a0+a1]
	vpaddq  ymm1, ymm1, ymm2    # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

	# Add the running carry to every lane
	vmovq   xmm0, rax
	vpbroadcastq ymm0, xmm0
	vpaddq  ymm1, ymm1, ymm0

	# Store result
	vmovdqu [rdx], ymm1

	# New carry = last element (the full chunk sum + old carry)
	vpextrq rax, ymm1, 3

	# Advance pointers and loop counter
	add     rsi, 32
	add     rdx, 32
	sub     r8, 4
	jnz     .Lmain_loop

.Ltail:
	test    rcx, rcx
	jz      .Ldone

.Ltail_loop:
	mov     r11, [rsi]
	add     rax, r11
	mov     [rdx], rax
	add     rsi, 8
	add     rdx, 8
	dec     rcx
	jnz     .Ltail_loop

.Ldone:
	vzeroupper
	ret
