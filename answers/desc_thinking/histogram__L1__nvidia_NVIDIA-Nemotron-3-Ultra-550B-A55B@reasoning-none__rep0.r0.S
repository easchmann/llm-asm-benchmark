.global histogram
.type histogram, @function

.text
histogram:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    #   rdi = n (long)
    #   rsi = data (const long*)
    #   rdx = nbins (long)
    #   rcx = hist (long*)
    movq    %rdi, %r10        # r10 = n (remaining count)
    movq    %rsi, %r11        # r11 = data pointer
    movq    %rdx, %r12        # r12 = nbins
    movq    %rcx, %r13        # r13 = hist pointer

    # ------------------------------------------------------------------
    # Phase 1: Zero the histogram array (hist[0..nbins-1] = 0)
    # ------------------------------------------------------------------
    testq   %r12, %r12
    jle     .L_data_loop      # nbins >= 1 per spec, but be safe

    movq    %r13, %rdi        # dest = hist
    movq    %r12, %rcx        # count = nbins
    xorl    %eax, %eax        # value = 0
    # rep stosq: store %rax to (%rdi), increment %rdi by 8, decrement %rcx
    rep stosq

    # ------------------------------------------------------------------
    # Phase 2: Process data elements and build histogram
    # ------------------------------------------------------------------
.L_data_loop:
    testq   %r10, %r10
    jle     .L_done           # n == 0 -> finished

    # Process up to 4 elements per iteration using scalar loads
    # (Vectorized scatter is not efficient on pre-AVX512, scalar is fine)
    cmpq    $4, %r10
    jl      .L_scalar_tail    # fewer than 4 left

    # Load 4 indices from data
    movq    (%r11), %rax
    movq    8(%r11), %rbx
    movq    16(%r11), %rcx
    movq    24(%r11), %rdx

    # Increment corresponding histogram bins
    # hist is in %r13
    addq    $1, (%r13,%rax,8)
    addq    $1, (%r13,%rbx,8)
    addq    $1, (%r13,%rcx,8)
    addq    $1, (%r13,%rdx,8)

    # Advance pointers
    addq    $32, %r11         # data += 4
    subq    $4, %r10          # n -= 4
    jmp     .L_data_loop

.L_scalar_tail:
    # Handle remaining 1, 2, or 3 elements
    movq    (%r11), %rax
    addq    $1, (%r13,%rax,8)
    decq    %r10
    je      .L_done

    movq    8(%r11), %rax
    addq    $1, (%r13,%rax,8)
    decq    %r10
    je      .L_done

    movq    16(%r11), %rax
    addq    $1, (%r13,%rax,8)
    # decq %r10 (not needed, loop ends)

.L_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
