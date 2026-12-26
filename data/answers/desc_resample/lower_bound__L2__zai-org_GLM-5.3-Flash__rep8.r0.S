# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each query key, performs a binary search for the smallest index i
# such that (i == n) or (sorted[i] >= key), and stores it in idx[t].
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    # Save callee-saved registers used as scratch storage.
    push    %rbx
    push    %r12

    mov     %rdi, %r12          # r12 = n (kept across the whole loop)

.Louter_loop:
    test    %rdx, %rdx          # any queries left?
    jz      .Ldone
    dec     %rdx                # one fewer query remaining

    mov     (%rcx), %rax        # rax = key
    add     $8, %rcx            # advance keys pointer

    xor     %r10d, %r10d        # lo = 0
    mov     %r12, %r11          # hi = n

.Lbin_search:
    cmp     %r11, %r10          # lo < hi ?
    jge     .Lstore
    lea     (%r10, %r11), %rbx  # rbx = lo + hi
    shr     $1, %rbx            # rbx = mid = (lo + hi) / 2

    cmp     (%rsi, %rbx, 8), %rax
                                # compare sorted[mid] with key
                                # AT&T: computes sorted[mid] - key
    jl      .Lgo_right          # sorted[mid] < key  ->  lo = mid + 1

    # sorted[mid] >= key : answer is mid or earlier
    mov     %rbx, %r11          # hi = mid
    jmp     .Lbin_search

.Lgo_right:
    lea     1(%rbx), %r10       # lo = mid + 1
    jmp     .Lbin_search

.Lstore:
    mov     %r10, (%r8)         # idx[t] = lo
    add     $8, %r8             # advance idx pointer
    jmp     .Louter_loop

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
