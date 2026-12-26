/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Branchless binary search (lower_bound) for each key.
 * Invariant: the answer lies in [base, base+len]. Each step probes
 * base[half] and advances base with cmov, so there are no data-dependent
 * branches. Requires n >= 1.
 *
 * Arguments (System V):  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # r12 = n
        mov     %rsi, %r13              # r13 = sorted
        mov     %rdx, %rbx              # rbx = remaining queries
        mov     %rcx, %r14              # r14 = current key pointer
        mov     %r8,  %r15              # r15 = current idx pointer

        test    %rbx, %rbx
        jz      .Lexit

.Louter:
        mov     (%r14), %r10            # r10 = key
        mov     %r13, %r11              # r11 = base
        mov     %r12, %rax              # rax = len

.Lsearch:
        cmp     $1, %rax
        jbe     .Ldone
        mov     %rax, %r9
        shr     $1, %r9                 # r9 = half = len / 2
        lea     (%r11,%r9,8), %rdx      # rdx = &base[half]
        mov     (%rdx), %rdi            # rdi = base[half]
        cmp     %r10, %rdi              # flags from rdi - key
        cmovl   %rdx, %r11              # if base[half] < key: base = base + half
        sub     %r9, %rax               # len -= half
        jmp     .Lsearch

.Ldone:
        mov     (%r11), %rdi            # rdi = *base
        xor     %edx, %edx
        cmp     %r10, %rdi              # flags from *base - key
        setl    %dl                     # rdx = (*base < key)
        mov     %r11, %rax
        sub     %r13, %rax
        sar     $3, %rax                # rax = base - sorted (in elements)
        add     %rdx, %rax              # result = index + (*base < key)
        mov     %rax, (%r15)            # idx[t] = result

        add     $8, %r14
        add     $8, %r15
        dec     %rbx
        jnz     .Louter

.Lexit:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
