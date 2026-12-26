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

    # r15 = n (from rdi)
    movq %rdi, %r15

    # r12 = sorted (from rsi)
    movq %rsi, %r12

    # r14 = keys (from rcx)
    movq %rcx, %r14

    # r13 = idx (from r8)
    movq %r8, %r13

    # rdx = q (number of queries)
    # Use rdx as the loop counter for queries

    # Outer loop: iterate over queries
    # r11 will be used as query index t
    xorq %r11, %r11

.outer_loop:
    # Check if t >= q
    cmpq %rdx, %r11
    jge .done

    # Load key = keys[t]
    # keys is in r14, t is in r11
    movq (%r14, %r11, 8), %r8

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
    movq (%r12, %r9, 8), %rcx   # rcx = sorted[mid]

    # Compare sorted[mid] with key (r8)
    # if sorted[mid] < key, then lo = mid + 1
    # else hi = mid
    cmpq %r8, %rcx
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
    movq %rax, (%r13, %r11, 8)

    # Next query
    incq %r11
    jmp .outer_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
