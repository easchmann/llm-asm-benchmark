# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each key, performs a binary search over the sorted array to find the
# first position at which the key could be inserted keeping the array
# sorted (i.e., the index of the first element >= key).
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    xor     r9, r9                  # t = 0 (query index)

.Louter:
    cmp     r9, rdx                 # t < q ?
    jge     .Ldone

    # load keys[t]
    mov     rax, r9
    shl     rax, 3
    mov     r10, [rcx + rax]        # r10 = keys[t]

    xor     r11, r11                # lo = 0
    mov     r12, rdi                # hi = n

.Linner:
    cmp     r11, r12                # while (lo < hi)
    jge     .Lstore

    # mid = lo + (hi - lo) / 2
    mov     rax, r12
    sub     rax, r11
    shr     rax, 1
    add     rax, r11                # rax = mid

    cmp     [rsi + rax*8], r10      # sorted[mid] vs keys[t]
    jl      .Lless

    # sorted[mid] >= key -> hi = mid
    mov     r12, rax
    jmp     .Linner

.Lless:
    # sorted[mid] < key -> lo = mid + 1
    lea     r11, [rax + 1]
    jmp     .Linner

.Lstore:
    # idx[t] = lo
    mov     rax, r9
    shl     rax, 3
    mov     [r8 + rax], r11
    inc     r9
    jmp     .Louter

.Ldone:
    ret
    .size lower_bound, . - lower_bound
