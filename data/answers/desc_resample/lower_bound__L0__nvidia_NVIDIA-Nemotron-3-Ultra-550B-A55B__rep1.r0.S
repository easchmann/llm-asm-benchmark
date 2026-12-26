.section .text
.globl lower_bound
.type lower_bound, @function
.p2align 4

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Register assignment:
    # r13 = n
    # r12 = sorted
    # r9  = q
    # r10 = keys
    # r11 = idx
    # r14 = loop index t
    # r8  = current key
    # rbx = lo
    # rcx = hi
    # rsi = mid
    # rdx = mid+1
    # rax = sorted[mid]

    movq    %rdi, %r13          # n
    movq    %rsi, %r12          # sorted
    movq    %rdx, %r9           # q
    movq    %rcx, %r10          # keys
    movq    %r8,  %r11          # idx

    xorq    %r14, %r14          # t = 0

.Lloop_t:
    cmpq    %r9, %r14
    jge     .Lend_loop_t

    # Load key = keys[t]
    movq    (%r10, %r14, 8), %r8

    # Binary search initialization
    xorq    %rbx, %rbx          # lo = 0
    movq    %r13, %rcx          # hi = n

.Lloop_bs:
    cmpq    %rbx, %rcx
    jge     .Lend_bs            # exit if lo >= hi

    # mid = lo + (hi - lo) / 2
    movq    %rcx, %rsi
    subq    %rbx, %rsi
    shrq    %rsi
    addq    %rbx, %rsi          # rsi = mid

    # Load sorted[mid]
    movq    (%r12, %rsi, 8), %rax

    # Compare key with sorted[mid] (signed comparison)
    cmpq    %rax, %r8           # sets flags for key - sorted[mid]

    # mid+1
    leaq    1(%rsi), %rdx

    # Branchless update:
    # if key > sorted[mid]  -> lo = mid+1
    # if key <= sorted[mid] -> hi = mid
    cmovg   %rdx, %rbx          # CMOVG: signed greater (key > sorted[mid])
    cmovle  %rsi, %rcx          # CMOVLE: signed less or equal (key <= sorted[mid])

    jmp     .Lloop_bs

.Lend_bs:
    # Store result: idx[t] = lo
    movq    %rbx, (%r11, %r14, 8)

    incq    %r14
    jmp     .Lloop_t

.Lend_loop_t:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
