    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # r11 = lo, rax = hi, r9 = mid, r10 = key

    test rdx, rdx
    jz .Ldone

.Louter:
    mov r10, [rcx]       # r10 = current key
    xor r11, r11         # lo = 0
    mov rax, rdi         # hi = n

.Lsearch:
    cmp r11, rax
    jae .Lsearch_done
    # mid = lo + (hi - lo) / 2
    sub r9, rax, r11
    shr r9, 1
    add r9, r11
    # r9 = mid
    lea rax, [rsi + r9*8]
    mov rax, [rax]       # rax = sorted[mid]
    cmp rax, r10
    jge .Lsearch_hi
    # sorted[mid] < key, so lo = mid + 1
    mov r11, r9
    inc r11
    jmp .Lsearch

.Lsearch_hi:
    # sorted[mid] >= key, so hi = mid
    mov rax, r9
    jmp .Lsearch

.Lsearch_done:
    # r11 = answer
    mov [r8], r11
    add rcx, 8
    add r8, 8
    dec rdx
    jnz .Louter

.Ldone:
    ret
