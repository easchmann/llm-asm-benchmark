.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push    rbx
    push    r12
    push    r13
    push    r14

    movq    rsi, r9         # r9 = sorted
    movq    rcx, r11        # r11 = keys
    movq    r8, r10         # r10 = idx

    xorq    r12, r12        # r12 = t = 0

.Lquery_loop:
    cmpq    r12, rdx
    jge     .Ldone

    # Load key = keys[t]
    movq    (r11, r12, 8), rax

    # Binary search: lo = 0, hi = n
    xorq    rcx, rcx        # lo = 0  (rcx = lo)
    movq    rdi, r13       # hi = n  (r13 = hi)

.Lbin_search:
    cmpq    r13, rcx
    jge     .Lsearch_done

    # mid = lo + (hi - lo) >> 1  computed as (lo + hi) >> 1
    movq    rcx, r14
    addq    r13, r14
    shrq    r14

    # Load sorted[mid] into rbx
    movq    (r9, r14, 8), rbx

    # Compare sorted[mid] >= key ?
    cmpq    rax, rbx
    jge     .Lgo_hi

    # sorted[mid] < key -> lo = mid + 1
    leaq    1(r14), rcx
    jmp     .Lbin_search

.Lgo_hi:
    movq    r14, r13        # hi = mid
    jmp     .Lbin_search

.Lsearch_done:
    # rcx (= lo) is the lower bound index, store it
    movq    rcx, (r10, r12, 8)

    incq    r12
    jmp     .Lquery_loop

.Ldone:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
