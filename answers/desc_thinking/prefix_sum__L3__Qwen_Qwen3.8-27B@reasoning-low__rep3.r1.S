	.text
	.code64
	.globl prefix_sum

prefix_sum:
	# rdi = n, rsi = a, rdx = out

	mov     r8, rdi             # r8 = n
	and     $-4, r8             # r8 = (n / 4) * 4
	mov     rcx, rdi
	sub     rcx, r8             # rcx = n % 4

	xor     rax, rax            # carry = 0

	test    r8, r8
	jz      .Ltail

.Lmain_loop:
	vmovdqu (rsi), ymm1         # Load 4 elements

	# Inclusive prefix sum within the 4-lane vector:
	#   [a0, a1, a2, a3]
	#   -> [a0, a0+a1, a1+a2, a2+a3]
	#   -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	vpsrldq $8, ymm1, ymm2      # [_, a0, a1, a2]
	vpaddq  ymm2, ymm1, ymm1    # [a0, a0+a1, a1+a2, a2+a3]
	vpsrldq $16, ymm1, ymm2     # [_, _, a0, a0+a1]
	vpaddq  ymm2, ymm1, ymm1    # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

	# Add the running carry to every lane
	vmovq   rax, xmm0
	vpbroadcastq xmm0, ymm0
	vpaddq  ymm0, ymm1, ymm1

	vmovdqu ymm1, (rdx)         # Store result

	# New carry = last element (the full chunk sum + old carry)
	vpextrq $3, ymm1, rax

	# Advance pointers and loop counter
	add     $32, rsi
	add     $32, rdx
	sub     $4, r8
	jnz     .Lmain_loop

.Ltail:
	test    rcx, rcx
	jz      .Ldone

.Ltail_loop:
	mov     (rsi), r11
	add     r11, rax
	mov     rax, (rdx)
	add     $8, rsi
	add     $8, rdx
	dec     rcx
	jnz     .Ltail_loop

.Ldone:
	vzeroupper
	ret
