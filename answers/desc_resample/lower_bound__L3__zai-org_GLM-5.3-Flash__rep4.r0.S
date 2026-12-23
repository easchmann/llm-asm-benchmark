# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each key, find the index of the first element of sorted[] that is
# >= key, or n if no such element exists, and store it in idx[].
#
# Per-key binary search over the interval [0, n):
#   invariant: all elements at positions < lo are < key,
#              the answer lies in [lo, lo + len).
#
# Registers:
#   rdi = n, rsi = sorted, rdx = q (remaining keys), rcx = keys ptr, r8 = idx ptr
#   rbx = current key (callee-saved, preserved for caller)
#   r10 = lo, r11 = len, r9 = mid, rax = half (inner-loop scratch)

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    push    %rbx

.Lloop:
    test    %rdx, %rdx
    jz      .Ldone
    mov     (%rcx), %rbx            # key
    xor     %r10d, %r10d            # lo = 0
    mov     %rdi, %r11              # len = n
.Lsearch:
    test    %r11, %r11
    jz      .Lstore
    mov     %r11, %rax
    shr     $1, %rax                # half = len >> 1
    lea     (%r10,%rax,1), %r9      # mid = lo + half
    cmp     %rbx, (%rsi,%r9,8)      # flags = sorted[mid] - key
    jae     .Lupper                 # sorted[mid] >= key -> boundary is at/before mid
    lea     1(%r9), %r10            # lo = mid + 1
    sub     %rax, %r11              # len = len - half - 1
    dec     %r11
    jmp     .Lsearch
.Lupper:
    mov     %rax, %r11              # len = half
    jmp     .Lsearch
.Lstore:
    mov     %r10, (%r8)
    add     $8, %r8
    add     $8, %rcx
    dec     %rdx
    jmp     .Lloop

.Ldone:
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound
