    .globl histogram
    .type histogram, @function
    .size histogram, .Lhistogram_end - histogram

histogram:
    # System V AMD64: rdi=n, rsi=data, rdx=nbins, rcx=hist
    # Callee-saved registers used: r12 (n), r14 (nbins), r15 (hist)

    pushq   %rbp
    pushq   %r12
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # --- Zero hist[0..nbins-1] ---
    movq    %r14, %rcx      # repeat count = nbins
    movq    %r15, %rdi      # destination = hist
    xorl    %eax, %eax      # zero value
    rep stosq

    # --- Main loop: hist[data[i]]++ for i = 0..n-1 ---
    testq   %r12, %r12
    je      .Ldone

    movq    %rsi, %rax      # rax = data pointer (advancing)
    movq    %r12, %rcx
    shrq    $2, %rcx        # rcx = n / 4 (full unrolled iterations)

.Lloop4:
    movq    (%rax),        %r8
    movq    8(%rax),       %r9
    movq    16(%rax),      %r10
    movq    24(%rax),      %r11
    incq    (%r15, %r8, 8)
    incq    (%r15, %r9, 8)
    incq    (%r15, %r10, 8)
    incq    (%r15, %r11, 8)
    addq    $32, %rax
    decq    %rcx
    jne     .Lloop4

    # --- Remainder (n mod 4) ---
    movq    %r12, %rcx
    andq    $3, %rcx

.Lloop_rem:
    movq    (%rax), %r8
    incq    (%r15, %r8, 8)
    addq    $8, %rax
    decq    %rcx
    jne     .Lloop_rem

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbp
    ret

.Lhistogram_end:
