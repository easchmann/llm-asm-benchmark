# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 arguments:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each query, a branchless binary search finds the first index i in [0, n]
# with i == n or sorted[i] >= key.
#
# Invariant: the answer lies in [base, base + len]. Each step probes
# sorted[base + half] and moves base forward with cmov when that element is
# less than the key. The final step checks sorted[base] to pick base or base+1.

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12

    test    %rdx, %rdx
    jle     .Ldone

.Lquery:
    mov     (%rcx), %rax            # rax = key
    xor     %r9d, %r9d              # r9  = base = 0
    mov     %rdi, %r10              # r10 = len  = n

.Lsearch:
    cmp     $1, %r10
    jbe     .Lfinal                 # while (len > 1)

    mov     %r10, %r11
    shr     $1, %r11                # r11 = half = len >> 1
    lea     (%r9, %r11), %rbx       # rbx = base + half
    mov     (%rsi, %rbx, 8), %r12   # r12 = sorted[base + half]
    cmp     %rax, %r12              # flags from r12 - key
    cmovl   %rbx, %r9               # if sorted[base+half] < key: base += half
    sub     %r11, %r10              # len -= half
    jmp     .Lsearch

.Lfinal:
    # result = base + (sorted[base] < key)
    mov     (%rsi, %r9, 8), %r12    # r12 = sorted[base]
    xor     %ebx, %ebx
    cmp     %rax, %r12
    setl    %bl
    add     %rbx, %r9
    mov     %r9, (%r8)              # idx[t] = result

    add     $8, %rcx                # next key
    add     $8, %r8                 # next idx slot
    sub     $1, %rdx
    jnz     .Lquery

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
