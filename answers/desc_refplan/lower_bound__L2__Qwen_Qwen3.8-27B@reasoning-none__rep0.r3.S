.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx

    test %rdx, %rdx
    jz .Ldone

.Louter:
    # rdx = number of keys remaining
    mov (%rcx), %r10          # r10 = current key
    xor %r11d, %r11d          # lo = 0
    mov %rdi, %rax            # hi = n

.Lsearch:
    # while lo < hi
    cmp %r11, %rax
    jae .Lfound              # if lo >= hi, done

    # mid = (lo + hi) >> 1
    mov %r11, %r12
    add %rax, %r12
    shr $1, %r12             # r12 = mid

    # r12 * 8 = offset into sorted
    lea (%rsi,%r12,8), %r13
    mov (%r13), %r14          # r14 = sorted[mid]
    cmp %r10, %r14             # compare sorted[mid] with key

    jge .Lgo_left            # if sorted[mid] >= key, hi = mid

.Lgo_right:
    # lo = mid + 1
    inc %r12
    mov %r12, %r11
    jmp .Lsearch

.Lgo_left:
    # hi = mid
    mov %r12, %rax
    jmp .Lsearch

.Lfound:
    # r11 = lo = result
    mov %r11, (%r8)
    add $8, %rcx
    add $8, %r8
    dec %rdx
    jnz .Louter

.Ldone:
    ret

.size lower_bound, .-lower_bound
