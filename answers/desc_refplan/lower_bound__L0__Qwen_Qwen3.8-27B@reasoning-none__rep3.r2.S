# x86-64 Linux, System V calling convention
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    .text
    .globl lower_bound

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx

    test rdx, rdx
    jle .done

    # Save n in r12 since we need it for each iteration
    mov r12, rdi

.outer_loop:
    # Load key into r10
    mov r10, [rcx]

    # Initialize lo = 0, hi = n
    xor r11, r11
    mov rax, r12

.inner_loop:
    # while (lo < hi)
    cmp r11, rax
    jge .inner_done

    # mid = lo + (hi - lo) / 2
    mov r9, rax
    sub r9, r11
    shr r9, 1
    add r9, r11

    # sorted[mid]
    mov rax, [rsi + r9*8]

    # if sorted[mid] < key then lo = mid + 1 else hi = mid
    cmp rax, r10
    jl .go_lo

    mov rax, r9
    jmp .inner_loop

.go_lo:
    lea r11, [r9 + 1]
    jmp .inner_loop

.inner_done:
    mov [r8], r11

    add rcx, 8
    add r8, 8
    dec rdx

    jg .outer_loop

.done:
    ret
