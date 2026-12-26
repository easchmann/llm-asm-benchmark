.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # Save callee-saved registers we will use
    pushq   %r12
    pushq   %r13

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdi, %r9          # r9 = n
    movq    %rsi, %r10         # r10 = sorted
    movq    %rdx, %r11         # r11 = q
    movq    %rcx, %r12         # r12 = keys
    movq    %r8,  %r13         # r13 = idx
    xorq    %rcx, %rcx         # rcx = t = 0

.outer_loop:
    cmpq    %rcx, %r11
    jle     .outer_done        # if t >= q, exit

    # Load key = keys[t]
    movq    (%r12,%rcx,8), %rax

    # Binary search: lo = 0, hi = n
    xorq    %rdx, %rdx         # lo = 0
    movq    %r9, %r8           # hi = n

.bin_loop:
    cmpq    %rdx, %r8
    jle     .bin_done          # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    movq    %r8, %rsi
    subq    %rdx, %rsi         # hi - lo
    shrq    $1, %rsi           # (hi - lo) / 2
    addq    %rdx, %rsi         # mid = lo + (hi - lo)/2

    # Compare sorted[mid] with key
    movq    (%r10,%rsi,8), %rdi
    cmpq    %rax, %rdi
    jl      .less              # if sorted[mid] < key

    # else hi = mid
    movq    %rsi, %r8
    jmp     .bin_loop

.less:
    # lo = mid + 1
    leaq    1(%rsi), %rdx
    jmp     .bin_loop

.bin_done:
    # Store result lo in idx[t]
    movq    %rdx, (%r13,%rcx,8)

    incq    %rcx
    jmp     .outer_loop

.outer_done:
    popq    %r13
    popq    %r12
    ret

.size lower_bound, .-lower_bound
