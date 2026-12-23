    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 *
 * Branch-free binary search (cmov) per key:
 *   first = 0, count = n
 *   while (count > 0) {
 *       step = count >> 1; it = first + step;
 *       if (sorted[it] < key) { first = it + 1; count -= step + 1; }
 *       else                  { count = step; }
 *   }
 *   idx[j] = first
 */

lower_bound:
    pushq   %rbx
    pushq   %r12
    testq   %rdx, %rdx
    je      .Ldone
    xorl    %r9d, %r9d              # j = 0

.Lkey_loop:
    movq    (%rcx,%r9,8), %r10      # key = keys[j]
    movq    %rdi, %rbx              # count = n
    xorl    %r11d, %r11d            # first = 0

    .p2align 4
.Lsearch:
    movq    %rbx, %rax
    shrq    %rax                    # step = count >> 1
    leaq    (%r11,%rax), %r12       # it = first + step
    leaq    1(%r12), %r12           # it = it + 1 (lea leaves flags alone)
    subq    %rax, %rbx
    leaq    -1(%rbx), %rbx          # count_right = count - step - 1
    cmpq    %r10, -8(%rsi,%r12,8)   # flags = sorted[it] - key
    cmovlq  %r12, %r11              # sorted[it] <  key: first = it + 1
    cmovgeq %rax, %rbx              # sorted[it] >= key: count = step
    testq   %rbx, %rbx
    jne     .Lsearch

    movq    %r11, (%r8,%r9,8)       # idx[j] = first
    incq    %r9
    cmpq    %rdx, %r9
    jne     .Lkey_loop

.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
