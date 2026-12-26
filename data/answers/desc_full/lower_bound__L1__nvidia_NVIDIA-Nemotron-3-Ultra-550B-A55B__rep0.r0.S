.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12                # save callee-saved register for loop index
    movq %rdi, %r11           # r11 = n (constant)
    movq %rdx, %r9            # r9 = q (loop count)
    xorq %r12, %r12           # r12 = t = 0

.Lloop_query:
    cmpq %r12, %r9
    jge .Lend_loop            # if t >= q, exit

    # load key = keys[t]
    movq (%rcx, %r12, 8), %rax

    # binary search initialization
    movq %r11, %r10           # high = n
    xorq %rdx, %rdx           # low = 0

.Lbinary_loop:
    cmpq %rdx, %r10
    jge .Lbinary_done         # if low >= high, done

    leaq (%rdx, %r10), %rdi   # rdi = low + high
    shrq $1, %rdi             # mid = (low + high) / 2 (unsigned)

    cmpq (%rsi, %rdi, 8), %rax # compare sorted[mid] with key
    jl .Lless_than

    # sorted[mid] >= key
    movq %rdi, %r10           # high = mid
    jmp .Lbinary_loop

.Lless_than:
    leaq 1(%rdi), %rdx        # low = mid + 1
    jmp .Lbinary_loop

.Lbinary_done:
    # store result: idx[t] = low
    movq %rdx, (%r8, %r12, 8)

    incq %r12
    jmp .Lloop_query

.Lend_loop:
    popq %r12
    ret

.size lower_bound, .-lower_bound
