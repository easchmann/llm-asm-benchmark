/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Branchless binary search for each key. Invariant: the answer lies in
 * [base, base+len]. While len > 1, probe sorted[base+half-1]; if it is
 * less than the key, move base up by half. The loop keeps len >= 1, so
 * base+len <= n and sorted[base] is always a valid read at the end.
 *
 * Register use on entry (SysV):
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12

    test    %rdx, %rdx
    jz      .Ldone
    xor     %r9d, %r9d                  # t = 0

.Lquery:
    mov     (%rcx,%r9,8), %r10          # r10 = key = keys[t]
    mov     %rdi, %rax                  # len = n
    xor     %r11d, %r11d                # base = 0
    cmp     $1, %rax
    jbe     .Lfinal

.Lloop:                                 # while (len > 1)
    mov     %rax, %rbx
    shr     $1, %rbx                    # rbx = half = len / 2
    lea     -1(%r11,%rbx), %r12         # r12 = base + half - 1
    cmpq    %r10, (%rsi,%r12,8)         # flags from sorted[base+half-1] - key
    lea     (%r11,%rbx), %r12           # r12 = base + half (lea keeps flags)
    cmovl   %r12, %r11                  # if sorted[...] < key: base += half
    sub     %rbx, %rax                  # len -= half
    cmp     $1, %rax
    ja      .Lloop

.Lfinal:                                # len == 1: answer = base + (sorted[base] < key)
    cmpq    %r10, (%rsi,%r11,8)
    setl    %al
    movzbl  %al, %eax
    add     %rax, %r11

    mov     %r11, (%r8,%r9,8)           # idx[t] = answer

    inc     %r9
    cmp     %rdx, %r9
    jb      .Lquery

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
