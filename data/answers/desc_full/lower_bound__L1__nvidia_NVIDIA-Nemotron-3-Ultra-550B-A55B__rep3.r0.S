.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %rbx, -24
    .cfi_offset %r12, -16
    .cfi_offset %r13, -8

    movq    %rdx, %r12          # r12 = q (number of queries)
    movq    %rcx, %r13          # r13 = keys
    xorq    %r9, %r9            # r9 = query index t

.LoopQuery:
    # Load key = keys[t]
    movq    (%r13,%r9,8), %rbx  # rbx = key

    # Binary search: low = 0, high = n
    xorq    %r10, %r10          # r10 = low
    movq    %rdi, %r11          # r11 = high

.LoopBin:
    cmpq    %r10, %r11
    jge     .LBinDone

    # mid = (low + high) >> 1
    leaq    (%r10,%r11), %rax
    shrq    $1, %rax

    # Load sorted[mid]
    movq    (%rsi,%rax,8), %rdx

    # mid_plus_1 = mid + 1
    leaq    1(%rax), %rcx

    # Compare sorted[mid] with key
    cmpq    %rbx, %rdx
    cmovl   %rcx, %r10          # if sorted[mid] < key: low = mid + 1
    cmovge  %rax, %r11          # else: high = mid

    jmp     .LoopBin

.LBinDone:
    # Store result low in idx[t]
    movq    %r10, (%r8,%r9,8)

    incq    %r9
    cmpq    %r12, %r9
    jl      .LoopQuery

    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    .cfi_def_cfa_offset 8

    ret

.size lower_bound, .-lower_bound
