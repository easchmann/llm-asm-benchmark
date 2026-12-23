/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, runs a branchless binary search. The invariant is that the
 * lower bound lies in [base, base+len]. Each step probes sorted[base+half]
 * and uses cmov to select the new base. After the loop, one final probe
 * decides between base and base+1.
 *
 * Callee-saved registers used: rbx, r12, r13, r14 (saved and restored).
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = sorted
    mov     %rcx, %r14              # r14 = keys
    mov     %r8,  %rbx              # rbx = idx

    test    %rdx, %rdx              # q == 0 ?
    jz      .Lexit

    xor     %r11d, %r11d           # t = 0

.Louter:
    mov     (%r14,%r11,8), %r9      # r9 = key = keys[t]
    xor     %r8d, %r8d              # base = 0
    mov     %r12, %rax              # len = n

.Linner:
    cmp     $1, %rax
    jbe     .Lfinal                 # len <= 1 -> finish
    mov     %rax, %rcx
    shr     $1, %rcx                # rcx = half = len / 2
    mov     %r8, %rdi
    add     %rcx, %rdi              # rdi = base + half
    mov     (%r13,%rdi,8), %r10     # r10 = sorted[base + half]
    cmp     %r9, %r10               # flags from r10 - r9
    cmovl   %rdi, %r8               # if sorted[base+half] < key: base = base + half
    sub     %rcx, %rax              # len -= half
    jmp     .Linner

.Lfinal:
    mov     (%r13,%r8,8), %r10      # r10 = sorted[base]
    xor     %ecx, %ecx
    cmp     %r9, %r10
    setl    %cl                     # cl = (sorted[base] < key)
    add     %rcx, %r8               # result = base + (sorted[base] < key)
    mov     %r8, (%rbx,%r11,8)      # idx[t] = result

    inc     %r11
    cmp     %rdx, %r11
    jb      .Louter

.Lexit:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
