    .section .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n (long)
    # rsi = data (const long *)
    # rdx = nbins (long)
    # rcx = hist (long *)

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = data
    movq    %rdx, %r13        # r13 = nbins
    movq    %rcx, %r14        # r14 = hist

    # Zero hist array using AVX (32 bytes / 4 longs per iter)
    testq   %r13, %r13
    jz      .Linit_done       # if nbins == 0 (should not happen per spec, but safe)
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r13, %rbp        # rbp = nbins (counter)
    movq    %r14, %r15        # r15 = hist pointer
.Linit_loop:
    vmovdqu %ymm0, (%r15)
    addq    $32, %r15
    subq    $4, %rbp
    jg      .Linit_loop
    # Handle remainder (nbins % 4)
    addq    $4, %rbp          # rbp = remainder (0..3)
    jz      .Linit_done
.Linit_rem:
    movq    $0, (%r15)
    addq    $8, %r15
    decq    %rbp
    jnz     .Linit_rem

.Linit_done:
    # Main loop: histogram
    testq   %rbx, %rbx
    jz      .Ldone
    movq    %rbx, %rbp        # rbp = n (loop counter)

.Lloop:
    # Load data[i]
    movq    (%r12), %rdi      # rdi = data[i]
    addq    $8, %r12

    # Increment hist[rdi]
    incq    (%r14, %rdi, 8)

    decq    %rbp
    jnz     .Lloop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size histogram, .-histogram
