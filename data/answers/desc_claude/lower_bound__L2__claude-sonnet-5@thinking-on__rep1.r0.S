    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    push    %r12

    xor     %rax, %rax             # rax = t = 0

.Louter:
    cmp     %rdx, %rax              # compare t - q
    jge     .Ldone                  # if t >= q, finished

    movq    (%rcx,%rax,8), %r9      # r9 = key = keys[t]
    xor     %r10, %r10              # r10 = lo = 0
    mov     %rdi, %r11              # r11 = hi = n

.Linner:
    cmp     %r11, %r10              # compare lo - hi
    jge     .Linner_done            # if lo >= hi, stop binary search

    mov     %r10, %r12
    add     %r11, %r12
    shr     $1, %r12                # r12 = mid = (lo + hi) / 2

    cmpq    %r9, (%rsi,%r12,8)      # flags = sorted[mid] - key
    jl      .Lless                  # if sorted[mid] < key, go right

    mov     %r12, %r11              # hi = mid
    jmp     .Linner

.Lless:
    lea     1(%r12), %r10           # lo = mid + 1
    jmp     .Linner

.Linner_done:
    mov     %r10, (%r8,%rax,8)      # idx[t] = lo
    inc     %rax
    jmp     .Louter

.Ldone:
    pop     %r12
    ret

    .size lower_bound, .-lower_bound
