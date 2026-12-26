.globl lower_bound
.text

lower_bound:
    # System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

key_loop:
    test    %rdx, %rdx
    jz      .done

    # Load current key into r10
    mov     (%rcx), %r10

    # lo = 0, hi = n
    xor     %r11d, %r11d          # lo = 0
    mov     %rdi, %rax            # hi = n

binary_search:
    cmp     %rax, %r11
    jge     .store_result          # lo >= hi -> done

    # mid = lo + (hi - lo) / 2
    mov     %rax, %r9
    sub     %r11, %r9              # r9 = hi - lo
    shr     %r9                    # r9 = (hi - lo) / 2
    add     %r11, %r9              # r9 = mid

    # Compare sorted[mid] with key using memory operand directly
    cmp     %r10, (%rsi, %r9, 8)   # sorted[mid] - key
    jge     .set_hi                # if sorted[mid] >= key -> hi = mid

    # sorted[mid] < key -> lo = mid + 1
    lea     1(%r9), %r11
    jmp     binary_search

.set_hi:
    mov     %r9, %rax              # hi = mid
    jmp     binary_search

.store_result:
    mov     %r11, (%r8)            # *idx = lo

    # Advance pointers and decrement count
    add     $8, %rcx
    add     $8, %r8
    dec     %rdx
    jmp     key_loop

.done:
    ret
