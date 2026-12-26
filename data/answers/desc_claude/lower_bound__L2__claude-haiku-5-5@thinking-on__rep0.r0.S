/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each t in [0, q): idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 *
 * Branchless binary search per key. Invariant: the answer lies in [base, base+len].
 * Each step probes sorted[base+half]; cmov selects the new base, so there are no
 * data-dependent branches inside the search loop.
 *
 * Registers:
 *   r12 = n (saved), r14 = t (query index)
 *   rsi = sorted, rcx = keys, rdx = q, r8 = idx
 *   r9  = key, r10 = base, r11 = len, rax = half, rdi = probe index, r13 = loaded value
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r12              # r12 = n
    test    %rdx, %rdx
    jle     .Ldone                  # nothing to do if q <= 0 (q >= 1 by contract)
    xor     %r14d, %r14d            # t = 0

.Louter:
    mov     (%rcx,%r14,8), %r9      # key = keys[t]
    xor     %r10d, %r10d            # base = 0
    mov     %r12, %r11              # len = n

.Lbs:
    cmp     $1, %r11
    jbe     .Lfinal                 # while len > 1
    mov     %r11, %rax
    shr     $1, %rax                # half = len / 2
    lea     (%r10,%rax), %rdi       # probe = base + half
    mov     (%rsi,%rdi,8), %r13     # v = sorted[probe]
    cmp     %r9, %r13               # flags from v - key
    cmovl   %rdi, %r10              # if v < key: base = probe
    sub     %rax, %r11              # len -= half
    jmp     .Lbs

.Lfinal:
    # len == 1: answer is base or base + 1
    xor     %eax, %eax
    mov     (%rsi,%r10,8), %r13     # v = sorted[base]
    cmp     %r9, %r13
    setl    %al                     # al = (v < key)
    add     %rax, %r10              # result = base + (v < key)
    mov     %r10, (%r8,%r14,8)      # idx[t] = result

    inc     %r14
    cmp     %rdx, %r14
    jb      .Louter

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
