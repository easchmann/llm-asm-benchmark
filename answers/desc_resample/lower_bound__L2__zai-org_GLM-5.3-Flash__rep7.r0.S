# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
#
# For each query t: idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
# Implemented as a binary search per query (high partition: sorted[mid] >= key).

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    # r9  = current key
    # r10 = lo
    # r11 = hi
    # rax = mid
.Lquery_loop:
    test %rdx, %rdx              # any queries left?
    je   .Ldone
    mov  (%rcx), %r9             # key = keys[t]
    add  $8, %rcx                # advance keys pointer
    xor  %r10d, %r10d            # lo = 0
    mov  %rdi, %r11              # hi = n

.Lbin_search:
    cmp  %r11, %r10              # flags = lo - hi
    jge  .Lfound                 # lo >= hi -> search finished
    mov  %r10, %rax
    add  %r11, %rax              # rax = lo + hi (both >= 0, no overflow)
    sar  $1, %rax                # mid = (lo + hi) >> 1
    cmp  %r9, (%rsi,%rax,8)      # flags = sorted[mid] - key
    jge  .Lgo_hi                 # sorted[mid] >= key -> go left half
    lea  1(%rax), %r10           # sorted[mid] < key -> lo = mid + 1
    jmp  .Lbin_search

.Lgo_hi:
    mov  %rax, %r11              # hi = mid
    jmp  .Lbin_search

.Lfound:
    mov  %r10, (%r8)             # idx[t] = lo
    add  $8, %r8                 # advance idx pointer
    dec  %rdx                    # --q
    jmp  .Lquery_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
