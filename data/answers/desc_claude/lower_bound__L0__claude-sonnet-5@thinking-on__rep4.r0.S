    .text
    .globl lower_bound
    .type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    push    %rbx
    push    %r12

    xor     %r9, %r9          # t = 0

.outer:
    cmp     %rdx, %r9
    jge     .done

    xor     %rax, %rax        # lo = 0
    mov     %rdi, %r10         # hi = n
    mov     (%rcx,%r9,8), %r11 # key = keys[t]

.inner:
    cmp     %r10, %rax         # lo - hi
    jge     .store             # if lo >= hi, exit inner loop

    mov     %r10, %rbx
    sub     %rax, %rbx         # rbx = hi - lo
    sar     $1, %rbx           # rbx = (hi - lo) / 2
    add     %rax, %rbx         # rbx = mid = lo + (hi-lo)/2

    mov     (%rsi,%rbx,8), %r12  # r12 = sorted[mid]
    cmp     %r11, %r12          # r12 - key
    jl      .lo_branch          # if sorted[mid] < key

    mov     %rbx, %r10          # hi = mid
    jmp     .inner

.lo_branch:
    lea     1(%rbx), %rax       # lo = mid + 1
    jmp     .inner

.store:
    mov     %rax, (%r8,%r9,8)   # idx[t] = lo
    inc     %r9
    jmp     .outer

.done:
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound
