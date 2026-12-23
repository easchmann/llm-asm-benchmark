# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64):
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register use:
#   r9  = query index t
#   r10 = current key
#   r11 = base index (search window start)
#   rax = window length
#   rbx = half, r12 = candidate index base+half

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12

    test    %rdx, %rdx
    jle     .Ldone

    xor     %r9d, %r9d                  # t = 0

.Lquery:
    mov     (%rcx,%r9,8), %r10          # key = keys[t]
    xor     %r11d, %r11d                # base = 0
    mov     %rdi, %rax                  # len = n

    # Invariant: answer lies in [base, base+len], and base+len <= n.
    # While len > 1: if sorted[base+half] < key then base += half;
    # then len -= half. Both branches keep the answer inside the window.
.Lloop:
    cmp     $1, %rax
    jbe     .Lfinal

    mov     %rax, %rbx
    shr     $1, %rbx                    # half = len / 2 (>= 1)
    lea     (%r11,%rbx), %r12           # cand = base + half
    cmp     %r10, (%rsi,%r12,8)         # flags from sorted[cand] - key
    cmovl   %r12, %r11                  # if sorted[cand] < key: base = cand
    sub     %rbx, %rax                  # len -= half
    jmp     .Lloop

.Lfinal:
    # base is in [0, n-1] here, so sorted[base] is a valid read.
    # result = base + (sorted[base] < key)
    cmp     %r10, (%rsi,%r11,8)         # flags from sorted[base] - key
    xor     %eax, %eax
    setl    %al
    add     %r11, %rax
    mov     %rax, (%r8,%r9,8)           # idx[t] = result

    inc     %r9
    cmp     %rdx, %r9
    jb      .Lquery

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
