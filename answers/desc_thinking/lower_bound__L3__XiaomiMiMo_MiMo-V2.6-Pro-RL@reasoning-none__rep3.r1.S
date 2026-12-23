.intel_syntax noprefix
.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi            # n
    mov     r13, rsi            # sorted
    mov     r14, rdx            # q
    mov     r15, rcx            # keys
    mov     rbp, r8             # idx

    xor     r10, r10            # i = 0

.qloop:
    cmp     r10, r14
    jge     .done

    mov     rax, [r15 + r10*8]  # key

    # binary search in sorted[0..n)
    xor     r8, r8              # lo = 0
    mov     r9, r12             # hi = n

.bloop:
    cmp     r8, r9
    jge     .bend

    mov     rdx, r8
    add     rdx, r9
    shr     rdx, 1              # mid

    mov     rcx, [r13 + rdx*8]  # sorted[mid]
    cmp     rcx, rax
    jge     .go_left            # sorted[mid] >= key -> hi = mid
    lea     r8, [rdx + 1]       # else lo = mid + 1
    jmp     .bloop

.go_left:
    mov     r9, rdx
    jmp     .bloop

.bend:
    mov     [rbp + r10*8], r8   # idx[i] = lo

    inc     r10
    jmp     .qloop

.done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
