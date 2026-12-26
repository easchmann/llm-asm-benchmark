/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 ABI:
 *   rdi: n
 *   rsi: sorted
 *   rdx: q
 *   rcx: keys
 *   r8:  idx
 */

.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r8

    # r15 = n (from rdi)
    movq %rdi, %r15

    # r12 = sorted (from rsi)
    movq %rsi, %r12

    # r11 = q (from rdx)
    movq %rdx, %r11

    # r13 = keys (from rcx)
    movq %rcx, %r13

    # r14 = idx (from r8)
    movq %r8, %r14

    # Outer loop: iterate over queries
    # r10 = query index t (0 to q-1)
    xorq %r10, %r10

.outer_loop:
    # Check if t >= q
    cmpq %r11, %r10
    jge .done

    # Load key = keys[t]
    # keys is in r13, t is in r10
    leaq (%r13, %r10, 8), %r8
    movq (%r8), %r8

    # Binary search on sorted[0..n-1]
    # lo = 0, hi = n
    xorq %rax, %rax      # lo = 0
    movq %r15, %rbx      # hi = n

.bs_loop:
    # while (lo < hi)
    cmpq %rbx, %rax
    jge .bs_done

    # mid = lo + (hi - lo) / 2
    movq %rbx, %r9       # r9 = hi
    subq %rax, %r9       # r9 = hi - lo
    sarq $1, %r9         # r9 = (hi - lo) / 2
    addq %rax, %r9       # r9 = mid = lo + (hi - lo)/2

    # Load sorted[mid]
    movq (%r12, %r9, 8), %r11   # r11 = sorted[mid]

    # Compare sorted[mid] with key (r8)
    cmpq %r8, %r11
    jl .go_lo

    # hi = mid
    movq %r9, %rbx
    jmp .bs_loop

.go_lo:
    # lo = mid + 1
    movq %r9, %rax
    incq %rax
    jmp .bs_loop

.bs_done:
    # Store result (lo = rax) into idx[t]
    movq %rax, (%r14, %r10, 8)

    # Next query
    incq %r10
    jmp .outer_loop

.done:
    # Restore callee-saved registers
    popq %r8
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
