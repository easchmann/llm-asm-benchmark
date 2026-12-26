	.text
	.globl sort8
	.type sort8, @function
sort8:
	# rdi = n (multiple of 8), rsi = a
	# convert n to number of groups
	shr rdi, 3
	jbe .done

.loop_groups:
	# insertion sort on the 8 longs starting at rsi
	# i = 1..7
	mov r8q, 1
.i_loop:
	cmp r8q, 8
	jge .i_done
	# key = a[i]
	mov rax, [rsi + r8q*8]
	# j = i - 1
	dec r8q
	mov rdx, r8q
.j_loop:
	cmp rdx, -1
	jl .j_done
	# compare a[j] > key
	mov r8q, [rsi + rdx*8]
	cmp rax, r8q          # key vs a[j]
	jg .j_shift           # if key > a[j], shift
	jmp .j_done
.j_shift:
	mov [rsi + (rdx+1)*8], r8q   # a[j+1] = a[j]
	dec rdx
	jmp .j_loop
.j_done:
	mov [rsi + (rdx+1)*8], rax   # a[j+1] = key
	mov r8q, rdx                  # next i = j+1
	inc r8q
	jmp .i_loop
.i_done:
	add rsi, 64
	dec rdi
	jnz .loop_groups
.done:
	ret

	.size sort8, .-sort8
