    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # rdx: remaining keys count
    # rcx: pointer to current key
    # r8: pointer to current idx slot

.Lkey_loop:
    test rdx, rdx
    je .Ldone
    mov r10, QWORD PTR [rcx]   # current key
    mov r11, 0                 # lo
    mov rax, rdi               # hi = n
.Lbin_search:
    # if lo >= hi, break
    cmp r11, rax
    jae .Lbin_search_done
    # mid = (lo + hi) / 2
    add r11, rax
    shr r11, 1
    mov r9, r11
    # val = sorted[r9]
    lea rax, [rsi + r9*8]
    mov rax, QWORD PTR [rax]
    # if val < key (signed), lo = mid + 1, else hi = mid
    cmp rax, r10
    jl .Lgo_lo
    # hi = mid
    mov rax, r9
    jmp .Lbin_search
.Lgo_lo:
    # lo = mid + 1
    add r11, 1
    jmp .Lbin_search
.Lbin_search_done:
    # r11 = result
    mov QWORD PTR [r8], r11
    # advance
    add rcx, 8
    add r8, 8
    dec rdx
    jmp .Lkey_loop
.Ldone:
    ret
    .size lower_bound, .-lower_bound
