.globl popcount
popcount:
	xor %rcx, %rcx              # rcx = 0 (outer loop counter)
	
.Louter_loop:
	cmp %rcx, %rdi              # if rcx >= n
	jge .Ldone                  # exit loop
	
	mov (%rsi, %rcx, 8), %rax   # rax = a[rcx]
	xor %r8, %r8                # r8 = 0 (bit count)
	
.Linner_loop:
	test %rax, %rax             # if rax == 0
	jz .Linner_done             # exit inner loop
	
	mov %rax, %r9               # r9 = rax
	dec %r9                     # r9 = rax - 1
	and %r9, %rax               # rax = rax & (rax - 1)
	inc %r8                     # r8++
	jmp .Linner_loop            # repeat
	
.Linner_done:
	mov %r8, (%rdx, %rcx, 8)    # counts[rcx] = r8
	inc %rcx                    # rcx++
	jmp .Louter_loop            # repeat outer loop
	
.Ldone:
	ret
