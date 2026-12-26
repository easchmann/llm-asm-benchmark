/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 *
 * For each key, idx[i] = index of the first element of sorted[0..n) that is
 * >= keys[i], or n if no such element exists.
 *
 * Branchless binary search (cmov-based), no calls, no AVX-512.
 *
 * Invariant: the answer lies in [base, base+len]. While len > 1, probe
 * sorted[base+half-1] with half = len/2. If it is < key, the answer is at
 * least base+half; otherwise it is at most base+half-1, which is still within
 * [base, base+len-half]. When len == 1, sorted[base] is the single remaining
 * probe, and the answer is base + (sorted[base] < key). n >= 1 guarantees
 * that base is always a valid index.
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    xor     %r14, %r14              # i = 0
    test    %rdx, %rdx
    jle     .Ldone                  # q <= 0: nothing to do

.Louter:
    mov     (%rcx,%r14,8), %r13     # key = keys[i]
    xor     %eax, %eax              # base = 0
    mov     %rdi, %r15              # len = n

.Lsearch:
    cmp     $1, %r15
    jbe     .Lfinal
    mov     %r15, %r10
    shr     $1, %r10                # half = len >> 1 (>= 1)
    lea     -1(%rax,%r10), %r11     # base + half - 1
    mov     (%rsi,%r11,8), %r11     # v = sorted[base + half - 1]
    lea     (%rax,%r10), %r12       # base + half
    cmp     %r13, %r11              # flags from v - key (signed)
    cmovl   %r12, %rax              # if v < key: base = base + half
    sub     %r10, %r15              # len -= half
    jmp     .Lsearch

.Lfinal:
    mov     (%rsi,%rax,8), %r11     # sorted[base]
    lea     1(%rax), %r12           # base + 1
    cmp     %r13, %r11
    cmovl   %r12, %rax              # if sorted[base] < key: result = base + 1
    mov     %rax, (%r8,%r14,8)      # idx[i] = result
    inc     %r14
    cmp     %rdx, %r14
    jb      .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
