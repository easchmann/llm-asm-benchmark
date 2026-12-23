.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # Save callee-saved registers
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq %rdx, %r10       # r10 = q (query count)
    movq %rcx, %r12       # r12 = keys (save pointer)
    movq %r8, %r13        # r13 = idx  (save pointer)
    xorq %r9, %r9         # r9 = t = 0 (query index)

    testq %r10, %r10
    jz .Lend_loop         # q >= 1 per spec, but handle gracefully

.Lquery_loop:
    # Load current key
    movq (%r12,%r9,8), %r11   # r11 = keys[t]

    # Binary search for lower bound
    xorq %rax, %rax           # low = 0
    movq %rdi, %rbx           # high = n

.Lbinary_loop:
    cmpq %rax, %rbx
    jge .Lbinary_done         # exit if low >= high

    # mid = (low + high) >> 1  (unsigned, safe for indices)
    movq %rax, %rdx
    addq %rbx, %rdx
    shrq %rdx                 # mid

    # Load sorted[mid]
    movq (%rsi,%rdx,8), %rcx  # rcx = sorted[mid]

    # Compare sorted[mid] < key (signed comparison)
    cmpq %r11, %rcx
    jl .Lless

    # sorted[mid] >= key => high = mid
    movq %rdx, %rbx
    jmp .Lbinary_loop

.Lless:
    # sorted[mid] < key => low = mid + 1
    leaq 1(%rdx), %rax
    jmp .Lbinary_loop

.Lbinary_done:
    # Store result: idx[t] = low
    movq %rax, (%r13,%r9,8)

    incq %r9
    cmpq %r9, %r10
    jne .Lquery_loop

.Lend_loop:
    # Restore callee-saved registers
    popq %r13
    .cfi_def_cfa_offset 24
    popq %r12
    .cfi_def_cfa_offset 16
    popq %rbx
    .cfi_def_cfa_offset 8
    ret

.size lower_bound, .-lower_bound
