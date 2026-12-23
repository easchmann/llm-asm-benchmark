.text
.globl lower_bound
.type lower_bound,@function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    xor     r9, r9              # key index i = 0

.key_loop:
    cmp     r9, rdx
    jge     .done

    mov     (rcx,r9,8), r10     # key value

    xor     rax, rax            # lo = 0
    mov     rdi, r11            # hi = n

.bsearch_loop:
    cmp     rax, r11
    jge     .store

    mov     r11, rbx
    sub     rax, rbx            # rbx = hi - lo
    shr     rbx, 1              # rbx = (hi-lo)/2
    add     rax, rbx            # mid = lo + (hi-lo)/2

    cmp     (rsi,rbx,8), r10    # compare sorted[mid] with key
    jl      .go_right

    mov     rbx, r11            # hi = mid
    jmp     .bsearch_loop

.go_right:
    lea     1(rbx), rax         # lo = mid + 1
    jmp     .bsearch_loop

.store:
    mov     rax, (r8,r9,8)      # idx[i] = lo

    inc     r9
    jmp     .key_loop

.done:
    ret

.size lower_bound, .-lower_bound
