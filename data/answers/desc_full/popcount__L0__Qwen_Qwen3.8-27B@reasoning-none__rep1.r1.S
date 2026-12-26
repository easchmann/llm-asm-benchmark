	.text
	.globl popcount
	.type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # rdi = n
    # rsi = a
    # rdx = counts

    test rdi, rdi
    jle .done

    mov r8, rsi        # r8 = a pointer
    mov r9, rdx        # r9 = counts pointer
    xor r10, r10       # r10 = i (loop index)

.loop:
    mov r11, r10
    sal r11, 3
    add r11, r8        # r11 = &a[i]
    mov rax, [r11]     # rax = a[i] = v
    xor r12, r12       # r12 = c = 0
    test rax, rax
    je .store
.popcnt_loop:
    mov rbx, rax
    dec rbx
    and rax, rbx
    inc r12
    test rax, rax
    jne .popcnt_loop
.store:
    mov r13, r10
    sal r13, 3
    add r13, r9        # r13 = &counts[i]
    mov [r13], r12     # counts[i] = c
    inc r10
    cmp r10, rdi
    jl .loop

.done:
    ret
