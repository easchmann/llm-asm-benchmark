.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # We'll process each key one by one
    test rdx, rdx
    jz .Ldone

.Louter:
    # rdx = remaining keys count
    # Load current key
    mov r10, (rcx)      # r10 = key
    mov r11, $0         # lo = 0
    mov rax, rdi        # hi = n

    # Binary search: while lo < hi
.Lsearch:
    cmp r11, rax        # compare lo with hi
    jge .Lfound         # if lo >= hi, we're done

    # mid = (lo + hi) / 2
    mov r9, r11
    add r9, rax
    shr r9, 1           # r9 = mid

    # Compare sorted[mid] with key (signed)
    mov rax, 8
    imul rax, r9        # rax = 8 * mid
    mov rax, (rsi)(rax,1)   # rax = sorted[mid]
    cmp rax, r10        # compare sorted[mid] with key

    jge .Lgo_lo         # if sorted[mid] >= key, hi = mid
    # else sorted[mid] < key, lo = mid + 1
    add r11, 1
    mov r11, r9
    add r11, $1         # lo = mid + 1
    jmp .Lsearch

.Lgo_lo:
    mov rax, r9         # hi = mid
    jmp .Lsearch

.Lfound:
    # r11 = lo, which is the lower bound index
    mov (r8), r11       # idx[i] = lo

    # Advance pointers
    add rcx, $8         # keys++
    add r8, $8          # idx++
    dec rdx             # remaining keys--
    jnz .Louter

.Ldone:
    ret

.size lower_bound, .-lower_bound
