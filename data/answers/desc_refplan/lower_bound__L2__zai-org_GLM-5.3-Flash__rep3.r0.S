```asm
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Sw덕...
```asm
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each key t: idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
.Lkey_loop:
    test %rdx, %rdx
    jz .Ldone

    mov (%rcx), %r10            # r10 = key
    xor %r11d, %r11d            # lo = 0
    mov %rdi, %rax              # hi = n

.Lsearch:
    cmp %rax, %r11              # lo < hi ?
    jge .Lstore
    lea (%r11,%rax), %r9        # mid = lo + hi
    shr $1, %r9                 # mid = (lo + hi) >> 1 (logical, no overflow)
    cmp (%rsi,%r9,8), %r10      # compare key with sorted[mid] (signed)
    jl .Lgo_hi                  # key < sorted[mid]  -> sorted[mid] >= key, hi = mid
    lea 1(%r9), %r11            # key >= sorted[mid] (sorted[mid] < key) -> lo = mid + 1
    jmp .Lsearch
.Lgo_hi:
    mov %r9, %rax               # hi = mid
    jmp .Lsearch

.Lstore:
    mov %r11, (%r8)             # idx[t] = lo
    add $8, %rcx
    add $8, %r8
    dec %rdx
    jmp .Lkey_loop

.Ldone:
    ret

    .size lower_bound, . - lower_bound
```
