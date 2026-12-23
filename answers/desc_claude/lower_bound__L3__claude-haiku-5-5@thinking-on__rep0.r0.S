/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For each key, idx[i] = index of the first sorted[j] >= keys[i],
 * or n if no such element exists.
 *
 * SysV AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %rbx             # rbx = n
    movq %rdx, %r14             # r14 = q
    xorq %r9, %r9               # r9  = i (key index)
    testq %r14, %r14
    jz    .Ldone

.Lkey:
    movq (%rcx,%r9,8), %r12     # r12 = key
    xorl %r13d, %r13d           # r13 = base = 0
    movq %rbx, %rax             # rax = len = n

    # Invariant: answer lies in [base, base+len], base+len <= n, len >= 1
.Lsearch:
    cmpq $1, %rax
    jbe  .Ltail

    movq %rax, %r10
    shrq $1, %r10               # r10 = half = len / 2
    leaq (%r13,%r10), %r11      # r11 = cand = base + half
    movq -8(%rsi,%r11,8), %rdx  # rdx = sorted[cand - 1]
    cmpq %r12, %rdx             # flags from sorted[cand-1] - key
    cmovl %r11, %r13            # if sorted[cand-1] < key: base = cand
    subq %r10, %rax             # len -= half
    jmp  .Lsearch

.Ltail:
    # len == 1: answer is base or base+1
    movq (%rsi,%r13,8), %rdx    # rdx = sorted[base]
    cmpq %r12, %rdx
    leaq 1(%r13), %r11
    cmovl %r11, %r13            # if sorted[base] < key: base += 1

    movq %r13, (%r8,%r9,8)      # idx[i] = base
    incq %r9
    cmpq %r14, %r9
    jb   .Lkey

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
