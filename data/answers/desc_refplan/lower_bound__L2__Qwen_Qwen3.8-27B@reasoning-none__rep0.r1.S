.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx

    test rdx, rdx
    jz .Ldone

.Louter:
    # rdx = number of keys remaining
    mov (%rcx), r10          # r10 = current key
    xor r11d, r11d           # lo = 0
    mov rdi, rax             # hi = n

.Lsearch:
    # while lo < hi
    cmp r11, rax
    jae .Lfound              # if lo >= hi, done

    # mid = (lo + hi) >> 1
    mov r12, r11
    add r12, rax
    shr r12, 1               # r12 = mid

    # r12 * 8 = offset into sorted
    lea r13, [rsi + r12*8]
    mov r14, (%r13)          # r14 = sorted[mid]
    cmp r14, r10             # compare sorted[mid] with key

    jl .Lgo_right            # if sorted[mid] < key, lo = mid + 1

.Lgo_left:
    # hi = mid
    mov rax, r12
    jmp .Lsearch

.Lgo_right:
    # lo = mid + 1
    add r12, 1
    mov r11, r12
    jmp .Lsearch

.Lfound:
    # r11 = lo = result
    mov [r8], r11
    add rcx, 8
    add r8, 8
    dec rdx
    jnz .Louter

.Ldone:
    ret

.size lower_bound, .-lower_bound
