    .text
    .globl histogram
    .type histogram, @function
    .size histogram, .-histogram

histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r12        # r12 = nbins
    mov %rcx, %r13        # r13 = hist
    mov %rsi, %r14        # r14 = data
    mov %rdi, %r15        # r15 = n

    # --- Phase 1: Zero hist[0..nbins-1] ---
    mov %r13, %rsi        # rsi = hist base
    mov %r12, %rbx        # rbx = nbins
    vxorps %ymm0, %ymm0, %ymm0

    # Bulk zero: 32 bytes (4 longs) per iteration
    mov %rbx, %rax
    shr $2, %rax          # rax = nbins / 4
    .Lzero_bulk:
    test %rax, %rax
    jz  .Lzero_tail
    vmovdqu %ymm0, (%rsi)
    addq  $32, %rsi
    decq  %rax
    jmp   .Lzero_bulk

    # Tail zero: remaining 0-3 longs
    .Lzero_tail:
    mov %rbx, %rax
    and $3, %rax          # rax = nbins % 4
    .Lzero_scalar:
    test %rax, %rax
    jz  .Lcount_start
    movq  $0, (%rsi)
    addq  $8, %rsi
    decq  %rax
    jmp   .Lzero_scalar

    .Lcount_start:
    # --- Phase 2: Count occurrences ---
    mov %r14, %rsi        # rsi = data base
    mov %r15, %rbx        # rbx = n

    # Main loop: process 4 elements per iteration
    mov %rbx, %rax
    shr $2, %rax          # rax = n / 4
    .Lcount4:
    test %rax, %rax
    jz  .Lcount_tail
    movq  (%rsi),      %r8
    movq  (%rsi, 8),   %r9
    movq  (%rsi, 16),  %r10
    movq  (%rsi, 24),  %r11
    movq  (%r13, %r8, 8),  %rdx
    incq  %rdx
    movq  %rdx, (%r13, %r8, 8)
    movq  (%r13, %r9, 8),  %rdx
    incq  %rdx
    movq  %rdx, (%r13, %r9, 8)
    movq  (%r13, %r10, 8), %rdx
    incq  %rdx
    movq  %rdx, (%r13, %r10, 8)
    movq  (%r13, %r11, 8), %rdx
    incq  %rdx
    movq  %rdx, (%r13, %r11, 8)
    addq  $32, %rsi
    decq  %rax
    jmp   .Lcount4

    # Tail: remaining 0-3 elements
    .Lcount_tail:
    mov %rbx, %rax
    and $3, %rax
    .Lcount_tail_loop:
    test %rax, %rax
    jz  .Ldone
    movq  (%rsi), %r8
    movq  (%r13, %r8, 8), %rdx
    incq  %rdx
    movq  %rdx, (%r13, %r8, 8)
    addq  $8, %rsi
    decq  %rax
    jmp   .Lcount_tail_loop

    .Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .note.GNU-stack,"",@progbits
