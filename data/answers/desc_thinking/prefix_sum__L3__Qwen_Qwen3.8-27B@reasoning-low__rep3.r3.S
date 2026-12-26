	.text
	.code64
	.globl prefix_sum

prefix_sum:
	# %rdi = n, %rsi = a, %rdx = out

	movq    %rdi, %r8             # r8 = n
	andq    $-4, %r8              # r8 = (n / 4) * 4
	movq    %rdi, %rcx
	subq    %r8, %rcx             # rcx = n % 4

	xorq    %rax, %rax            # carry = 0

	testq   %r8, %r8
	je      .Ltail

.Lmain_loop:
	vmovdqu (%rsi), %ymm1         # Load 4 elements

	# Inclusive prefix sum within the 4-lane vector
	vpsrldq $8, %ymm1, %ymm2      # [_, a0, a1, a2]
	vpaddq  %ymm2, %ymm1, %ymm1   # [a0, a0+a1, a1+a2, a2+a3]
	vpsrldq $16, %ymm1, %ymm2     # [_, _, a0, a0+a1]
	vpaddq  %ymm2, %ymm1, %ymm1   # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

	# Add the running carry to every lane
	vmovq   %rax, %xmm0
	vpbroadcastq %xmm0, %ymm0
	vpaddq  %ymm0, %ymm1, %ymm1

	vmovdqu %ymm1, (%rdx)         # Store result

	# New carry = last element (the full chunk sum + old carry)
	vextracti128 $1, %ymm1, %xmm0
	vpextrq    $1, %xmm0, %rax

	# Advance pointers and loop counter
	addq    $32, %rsi
	addq    $32, %rdx
	subq    $4, %r8
	jne     .Lmain_loop

.Ltail:
	testq   %rcx, %rcx
	je      .Ldone

.Ltail_loop:
	movq    (%rsi), %r11
	addq    %r11, %rax
	movq    %rax, (%rdx)
	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rcx
	jne     .Ltail_loop

.Ldone:
	vzeroupper
	ret
