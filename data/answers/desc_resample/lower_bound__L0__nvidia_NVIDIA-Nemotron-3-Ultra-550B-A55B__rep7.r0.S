.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Move arguments to callee-saved registers
    mov rbx, rdx        # rbx = q
    mov r12, rcx        # r12 = keys
    mov r13, r8         # r13 = idx
    mov r14, rsi        # r14 = sorted
    mov r15, rdi        # r15 = n

    xor rdi, rdi        # rdi = t = 0

outer_loop:
    cmp rdi, rbx
    jge end_loop

    mov rsi, [r12 + rdi*8]   # rsi = keys[t]
    xor r8, r8               # r8 = lo = 0
    mov r9, r15              # r9 = hi = n

inner_loop:
    cmp r8, r9
    jge store_idx

    mov rax, r9
    sub rax, r8
    shr rax, 1
    add rax, r8              # rax = mid
    mov rcx, [r14 + rax*8]   # rcx = sorted[mid]
    cmp rcx, rsi             # compare sorted[mid] with key (signed)
    lea r10, [rax + 1]       # r10 = mid + 1
    cmovl r8, r10            # if sorted[mid] < key, lo = mid + 1
    cmovge r9, rax           # else hi = mid
    jmp inner_loop

store_idx:
    mov [r13 + rdi*8], r8    # idx[t] = lo
    inc rdi
    jmp outer_loop

end_loop:
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
