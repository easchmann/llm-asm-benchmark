.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: save all callee-saved registers we modify
    pushq   %rbx            # will hold keys
    pushq   %r12            # will hold loop counter t
    pushq   %r13            # will hold idx pointer
    pushq   %r14            # will hold sorted pointer
    pushq   %r15            # will hold n

    # Argument registers per System V AMD64 ABI:
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = sorted
    movq    %rdx, %r11      # r11 = q (caller-saved, ok for leaf)
    movq    %rcx, %rbx      # rbx = keys
    movq    %r8,  %r13      # r13 = idx
    xorq    %r12, %r12      # r12 = t = 0

.loop_t:
    cmpq    %r12, %r11      # compare t with q
    jge     .done           # if t >= q, exit

    movq    (%rbx,%r12,8), %rax   # rax = keys[t]
    xorq    %rsi, %rsi            # lo = 0
    movq    %r15, %rdx            # hi = n

.loop_bin:
    cmpq    %rsi, %rdx            # compare lo with hi
    jge     .bin_done             # if lo >= hi, binary search done

    movq    %rdx, %rcx
    subq    %rsi, %rcx            # rcx = hi - lo
    shrq    $1, %rcx              # rcx = (hi - lo) / 2
    addq    %rsi, %rcx            # rcx = mid = lo + (hi - lo)/2

    cmpq    %rax, (%r14,%rcx,8)   # compare key (rax) with sorted[mid]
    leaq    1(%rcx), %rdi         # rdi = mid + 1
    cmovl   %rdi, %rsi            # if sorted[mid] < key: lo = mid + 1
    cmovge  %rcx, %rdx            # else (sorted[mid] >= key): hi = mid
    jmp     .loop_bin

.bin_done:
    movq    %rsi, (%r13,%r12,8)   # idx[t] = lo
    incq    %r12                  # t++
    jmp     .loop_t

.done:
    # Epilogue: restore callee-saved registers in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.size lower_bound, .-lower_bound
