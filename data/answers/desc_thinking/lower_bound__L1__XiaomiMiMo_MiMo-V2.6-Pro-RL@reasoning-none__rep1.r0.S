.intel_syntax noprefix

# System V AMD64 ABI calling convention (for reference):
#   rdi : long n        (number of elements in `sorted`)
#   rsi : const long *sorted
#   rdx : long q        (number of queries)
#   rcx : const long *keys
#   r8  : long *idx     (output array)

.globl lower_bound
lower_bound:
    # ---------------------------------------------------------------
    #  Register allocation
    # ---------------------------------------------------------------
    #   rdi : n
    #   rsi : sorted
    #   rdx : q
    #   rcx : keys
    #   r8  : idx
    #
    #   rbx : loop counter (bytes remaining / index)
    #   r9  : base pointer to `keys` for current iteration
    #   r10 : base pointer to `idx`  for current iteration
    #   r11 : base pointer to `sorted`
    #
    #   xmm0 : key0 (broadcast)
    #   xmm1 : sorted mid values
    #   rax  : low index
    #   r12  : high index
    #   r13  : mid index
    #   r14  : mid value
    # ---------------------------------------------------------------

    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14

    # Save parameters into callee-saved registers
    mov     r11, rsi        # r11 = sorted
    mov     r9,  rcx        # r9  = keys
    mov     r10, r8         # r10 = idx

    # Main loop over queries (rdx = q)
    xor     ebx, ebx        # ebx = t = 0

.Lquery_loop:
    cmp     rbx, rdx
    jge     .Ldone

    # Load keys[t] into xmm0 and broadcast to all 64-bit lanes
    movsd   xmm0, [r9 + rbx*8]
    # Broadcasting the lower 64 bits to all 128 bits:
    movlhps xmm0, xmm0      # duplicate lower 64 bits to upper 64 bits

    # ---------------------------------------------------------------
    #  Binary search bounds: lo = rax, hi = r12
    # ---------------------------------------------------------------
    xor     eax, eax        # lo = 0
    mov     r12, rdi        # hi = n

.Lbin_search:
    cmp     rax, r12
    jge     .Lsearch_done

    # mid = lo + (hi - lo) >> 1
    mov     r13, rax
    add     r13, r12
    shr     r13, 1          # r13 = mid

    # Load sorted[mid] into xmm1
    movsd   xmm1, [r11 + r13*8]

    # Compare sorted[mid] with key
    #   If sorted[mid] >= key, then hi = mid; else lo = mid + 1
    movsd   xmm2, xmm0
    minsd   xmm2, xmm1      # xmm2 = min(key, sorted[mid])
    ucomisd xmm2, xmm0      # if min == key, then sorted[mid] >= key
    je      .Lgo_hi         #   yes -> hi = mid

    # sorted[mid] < key  ->  lo = mid + 1
    lea     eax, [r13 + 1]
    jmp     .Lbin_search

.Lgo_hi:
    mov     r12, r13
    jmp     .Lbin_search

.Lsearch_done:
    # lo (already in rax) is the lower bound index
    mov     [r10 + rbx*8], rax

    inc     rbx
    jmp     .Lquery_loop

.Ldone:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
