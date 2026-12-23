.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push    rbx
    push    r12
    push    r13
    push    r14

    mov     r9,  rsi        # r9 = sorted
    mov     r11, rcx        # r11 = keys
    mov     r10, r8         # r10 = idx

    xor     r12, r12        # r12 = t = 0

.Lquery_loop:
    cmp     r12, rdx
    jge     .Ldone

    # Load key = keys[t]
    mov     rax, [r11 + r12*8]

    # Binary search: lo = 0, hi = n
    xor     ecx, ecx        # lo = 0  (rcx = lo)
    mov     r13, rdi        # hi = n  (r13 = hi)

.Lbin_search:
    cmp     rcx, r13
    jge     .Lsearch_done

    # mid = lo + (hi - lo) >> 1  computed as (lo + hi) >> 1
    mov     r14, rcx
    add     r14, r13
    shr     r14, 1

    # Load sorted[mid] into rbx
    mov     rbx, [r9 + r14*8]

    # Compare sorted[mid] >= key ?
    cmp     rbx, rax
    jge     .Lgo_hi

    # sorted[mid] < key -> lo = mid + 1
    lea     rcx, [r14 + 1]
    jmp     .Lbin_search

.Lgo_hi:
    mov     r13, r14        # hi = mid
    jmp     .Lbin_search

.Lsearch_done:
    # rcx (= lo) is the lower bound index, store it
    mov     [r10 + r12*8], rcx

    inc     r12
    jmp     .Lquery_loop

.Ldone:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
