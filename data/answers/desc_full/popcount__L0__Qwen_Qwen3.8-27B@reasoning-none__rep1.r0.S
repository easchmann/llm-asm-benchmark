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
    lea r11, [r8 + r10*8]      # r11 = &a[i]
    mov rax, [r11]             # rax = a[i] = v
    xor r12, r12               # r12 = c = 0
    test rax, rax
    je .store
.popcnt_loop:
    mov rbx, rax               # rbx = v
    dec rbx                     # rbx = v - 1
    and rax, rbx               # v = v & (v-1)
    inc r12                    # c++
    test rax, rax
    jne .popcnt_loop
.store:
    lea r13, [r9 + r10*8]      # r13 = &counts[i]
    mov [r13], r12             # counts[i] = c
    inc r10                    # i++
    cmp r10, rdi
    jl .loop

.done:
    ret
