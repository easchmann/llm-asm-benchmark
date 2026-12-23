.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # Argument registers (System V AMD64 ABI):
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdi, %r9          # %r9 = n (constant)
    movq    %rsi, %r10         # %r10 = sorted (base)
    movq    %rdx, %r11         # %r11 = q (constant)
    movq    %rcx, %rbx         # %rbx = keys (base)
    # %r8 = idx (base) already in place
    xorq    %r12, %r12         # %r12 = t = 0

.loop_t:
    cmpq    %r12, %r11
    jge     .done              # if t >= q, exit

    movq    (%rbx,%r12,8), %rax    # %rax = keys[t]
    xorq    %rsi, %rsi             # lo = 0
    movq    %r9, %rdx              # hi = n

.loop_bin:
    cmpq    %rsi, %rdx
    jge     .bin_done          # if lo >= hi, binary search done

    movq    %rdx, %rcx
    subq    %rsi, %rcx         # rcx = hi - lo
    shrq    $1, %rcx           # rcx = (hi - lo) / 2
    addq    %rsi, %rcx         # rcx = mid = lo + (hi - lo)/2

    cmpq    %rax, (%r10,%rcx,8)    # compare sorted[mid] with key
    leaq    1(%rcx), %rdi          # %rdi = mid + 1
    cmovl   %rdi, %rsi             # if sorted[mid] < key: lo = mid + 1
    cmovge  %rcx, %rdx             # else: hi = mid
    jmp     .loop_bin

.bin_done:
    movq    %rsi, (%r8,%r12,8)     # idx[t] = lo
    incq    %r12
    jmp     .loop_t

.done:
    popq    %r12
    popq    %rbx
    retq

.size lower_bound, .-lower_bound
