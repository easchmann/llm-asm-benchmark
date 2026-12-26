.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will use (r12, r13)
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jz      .Ldone

.Louter_loop:
    # Load current key
    movq    (%rcx), %r9
    addq    $8, %rcx

    # Binary search: low in %r10, high in %r11
    xorq    %r10, %r10          # low = 0
    movq    %rdi, %r11          # high = n

.Lbin_loop:
    cmpq    %r10, %r11
    jge     .Lbin_done

    # mid = (low + high) >> 1
    movq    %r10, %rax
    addq    %r11, %rax
    shrq    $1, %rax

    # mid_plus_1 = mid + 1
    leaq    1(%rax), %r13

    # val = sorted[mid]
    movq    (%rsi,%rax,8), %r12

    # Compare val with key
    cmpq    %r9, %r12
    # if val < key: low = mid + 1
    cmovl   %r13, %r10
    # if val >= key: high = mid
    cmovge  %rax, %r11

    jmp     .Lbin_loop

.Lbin_done:
    # Store result (low) into idx
    movq    %r10, (%r8)
    addq    $8, %r8

    decq    %rdx
    jnz     .Louter_loop

.Ldone:
    popq    %r13
    popq    %r12
    ret

.size lower_bound, .-lower_bound
