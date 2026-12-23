# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64 ABI:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key, binary search for the first position p such that
# sorted[p] >= key (or n if none), and store p in idx.
#
# Saves callee-saved registers used as persistent pointers.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx             # rbx = n
    mov  %rsi, %r12             # r12 = sorted
    mov  %rdx, %r13             # r13 = q (remaining keys)
    mov  %rcx, %r14             # r14 = keys
    mov  %r8,  %r15             # r15 = idx

.Lquery:
    test %r13, %r13             # any keys left?
    jz   .Ldone
    mov  (%r14), %rax           # rax = key (stays unchanged during search)
    xor  %r10, %r10             # r10 = lo = 0
    mov  %rbx,  %r11            # r11 = hi = n
.Lsearch:
    cmp  %r11, %r10             # lo >= hi ?
    jae  .Lstore
    mov  %r10, %r9
    add  %r11, %r9
    shr  $1,  %r9               # r9 = mid = (lo + hi) / 2
    mov  (%r12,%r9,8), %rdx     # rdx = sorted[mid]
    cmp  %rax, %rdx             # sorted[mid] vs key
    lea  1(%r9), %rdx           # rdx = mid + 1
    cmovl %rdx, %r10            # sorted[mid] < key  -> lo = mid + 1
    cmovge %r9, %r11            # sorted[mid] >= key -> hi = mid
    jmp  .Lsearch
.Lstore:
    mov  %r10, (%r15)           # idx[i] = lo (== hi)
    add  $8, %r14
    add  $8, %r15
    dec  %r13
    jmp  .Lquery
.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size lower_bound, . - lower_bound
