.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12                # save callee-saved: query index t
    pushq %r13                # save callee-saved: n
    pushq %r14                # save callee-saved: q

    movq %rdi, %r13           # r13 = n
    movq %rdx, %r14           # r14 = q
    # rsi = sorted (2nd arg, preserved)
    # rcx = keys   (4th arg, preserved)
    # r8  = idx    (5th arg, preserved)
    xorq %r12, %r12           # r12 = t = 0

.Lloop_query:
    cmpq %r12, %r14
    jge .Lend_loop            # if t >= q, exit

    movq (%rcx, %r12, 8), %rax  # rax = keys[t]

    movq %r13, %r10           # high = n
    xorq %rdx, %rdx           # low = 0

.Lbinary_loop:
    cmpq %rdx, %r10
    jge .Lbinary_done         # if low >= high, done

    leaq (%rdx, %r10), %r11   # r11 = low + high
    shrq $1, %r11             # mid = (low + high) / 2 (unsigned, indices non-negative)

    # Compare sorted[mid] with key: want to jump if sorted[mid] < key
    # cmpq %rax, (%rsi, %r11, 8)  computes sorted[mid] - key
    # jl jumps if result < 0 (signed), i.e., sorted[mid] < key
    cmpq %rax, (%rsi, %r11, 8)
    jl .Lless_than

    # sorted[mid] >= key
    movq %r11, %r10           # high = mid
    jmp .Lbinary_loop

.Lless_than:
    leaq 1(%r11), %rdx        # low = mid + 1
    jmp .Lbinary_loop

.Lbinary_done:
    movq %rdx, (%r8, %r12, 8) # idx[t] = low

    incq %r12
    jmp .Lloop_query

.Lend_loop:
    popq %r14
    popq %r13
    popq %r12
    ret

.size lower_bound, .-lower_bound
