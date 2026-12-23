    .text
    .globl lower_bound
    .type  lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n -> rdi, sorted -> rsi, q -> rdx, keys -> rcx, idx -> r8
#
# Register usage:
#   rdi : saved copy of n on stack (also used as scratch for loaded element)
#   rsi : base pointer of sorted
#   rdx : remaining key count
#   rcx : current key pointer (advances by 8)
#   r8  : current idx pointer   (advances by 8)
#   r10 : current key
#   r11 : lo
#   rax : hi
#   r9  : mid / scratch
lower_bound:
    push %rdi                    # save n on the stack

.Lkey_loop:
    test %rdx, %rdx              # any keys left?
    je .Ldone

    mov (%rcx), %r10             # r10 = keys[t]
    mov (%rsp), %rax             # rax = hi = n
    xor %r11d, %r11d             # r11 = lo = 0

.Lsearch:
    cmp %r11, %rax               # hi - lo
    jle .Lstore                  # if hi <= lo, search finished
    mov %rax, %r9
    sub %r11, %r9                # r9   = hi - lo  (positive)
    shr $1, %r9                  # r9   = (hi - lo) / 2
    add %r11, %r9                # r9   = mid = lo + (hi - lo) / 2
    mov (%rsi,%r9,8), %rdi       # rdi  = sorted[mid]
    cmp %r10, %rdi               # sorted[mid] - key (signed)
    jge .Lset_hi                 # sorted[mid] >= key  ->  hi = mid
    lea 1(%r9), %r11             # sorted[mid] <  key  ->  lo = mid + 1
    jmp .Lsearch
.Lset_hi:
    mov %r9, %rax                # hi = mid
    jmp .Lsearch

.Lstore:
    mov %r11, (%r8)              # idx[t] = lo
    add $8, %rcx                 # advance keys
    add $8, %r8                  # advance idx
    dec %rdx                     # one fewer key to process
    jmp .Lkey_loop

.Ldone:
    pop %rdi                     # restore n
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
