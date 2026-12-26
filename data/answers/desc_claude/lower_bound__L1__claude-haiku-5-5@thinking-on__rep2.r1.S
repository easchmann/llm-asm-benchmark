/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * Arguments (System V AMD64):
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Per query (branchless lower_bound, requires n >= 1):
 *   base = 0, len = n
 *   while len > 1:
 *       half = len >> 1
 *       if sorted[base + half] < key: base += half
 *       len -= half
 *   idx = base + (sorted[base] < key)
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rbx          # rbx = n
    mov     %rsi, %r12          # r12 = sorted
    xor     %r13d, %r13d        # r13 = t = 0

.Lquery:
    cmp     %rdx, %r13
    jge     .Ldone

    mov     (%rcx,%r13,8), %r14 # r14 = key = keys[t]
    xor     %r9d, %r9d          # r9  = base = 0
    mov     %rbx, %r10          # r10 = len = n

.Lsearch:
    cmp     $1, %r10
    jbe     .Lfinal
    mov     %r10, %rax
    shr     $1, %rax            # rax = half = len >> 1
    lea     (%r9,%rax), %rdi    # rdi = cand = base + half
    mov     (%r12,%rdi,8), %r11 # r11 = sorted[cand]
    cmp     %r14, %r11          # flags from sorted[cand] - key
    cmovl   %rdi, %r9           # if sorted[cand] < key: base = cand
    sub     %rax, %r10          # len -= half
    jmp     .Lsearch

.Lfinal:
    mov     (%r12,%r9,8), %r11  # r11 = sorted[base]
    cmp     %r14, %r11
    setl    %al
    movzbq  %al, %rax
    add     %r9, %rax           # rax = base + (sorted[base] < key)
    mov     %rax, (%r8,%r13,8)  # idx[t] = result

    inc     %r13
    jmp     .Lquery

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
