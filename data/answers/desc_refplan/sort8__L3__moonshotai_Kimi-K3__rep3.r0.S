    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 * Sorts each consecutive group of 8 signed 64-bit elements in place.
 *   rdi = n (positive multiple of 8)
 *   rsi = a
 * Register use:
 *   rdi = remaining group count (n >> 3)
 *   rsi = pointer to current group (advances 64 bytes per group)
 *   rcx = i, outer insertion index (1..7)
 *   rax = key being inserted
 *   rdx = j, inner scan index
 *   r8  = a[j] temporary
 * Only caller-saved registers are used; no calls, no stack.
 */
sort8:
    shrq    $3, %rdi                # rdi = number of 8-element groups

.Lgroup:
    movq    $1, %rcx                # i = 1

.Louter:                            # while (i < 8)
    movq    (%rsi,%rcx,8), %rax     # key = a[i]
    leaq    -1(%rcx), %rdx          # j = i - 1

.Linner:                            # while (j >= 0 && a[j] > key)
    testq   %rdx, %rdx
    js      .Linsert                # j < 0: stop
    movq    (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmpq    %rax, %r8
    jle     .Linsert                # a[j] <= key (signed): stop
    movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    decq    %rdx                    # j--
    jmp     .Linner

.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq    %rcx                    # i++
    cmpq    $8, %rcx
    jl      .Louter

    addq    $64, %rsi               # next group of 8 longs
    decq    %rdi
    jne     .Lgroup

    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
