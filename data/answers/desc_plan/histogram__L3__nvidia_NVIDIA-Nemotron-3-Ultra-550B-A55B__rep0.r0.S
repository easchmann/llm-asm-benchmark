.text
.globl histogram
.type histogram, @function

histogram:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save arguments to callee-saved registers
    movq    %rcx, %rbx        # RBX = hist (base pointer)
    movq    %rdi, %r12        # R12 = n
    movq    %rsi, %r13        # R13 = data

    # ========== Zero histogram ==========
    movq    %rbx, %r14        # R14 = running pointer for zeroing
    movq    %rdx, %rdi        # RDI = nbins (counter)
    vxorpd  %ymm0, %ymm0, %ymm0   # YMM0 = 0

.Lzero_vec:
    cmpq    $4, %rdi
    jl      .Lzero_scalar
    vmovdqu %ymm0, (%r14)     # Store 4 zeros (32 bytes)
    addq    $32, %r14
    subq    $4, %rdi
    jmp     .Lzero_vec

.Lzero_scalar:
    testq   %rdi, %rdi
    je      .Lzero_done
    movq    $0, (%r14)
    addq    $8, %r14
    decq    %rdi
    jmp     .Lzero_scalar

.Lzero_done:
    # ========== Main histogram computation ==========
    movq    %r12, %rdi        # RDI = n (remaining elements)
    movq    %r13, %rsi        # RSI = data (current pointer)

.Lvec_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vmovdqu (%rsi), %ymm0     # Load 4 data elements (unaligned)
    vextracti128 $1, %ymm0, %xmm1   # High 128 bits (elements 2,3)
    vpextrq $0, %xmm0, %r8    # Element 0
    vpextrq $1, %xmm0, %r9    # Element 1
    vpextrq $0, %xmm1, %r10   # Element 2
    vpextrq $1, %xmm1, %r11   # Element 3

    addq    $1, (%rbx,%r8,8)  # hist[R8]++
    addq    $1, (%rbx,%r9,8)  # hist[R9]++
    addq    $1, (%rbx,%r10,8) # hist[R10]++
    addq    $1, (%rbx,%r11,8) # hist[R11]++

    addq    $32, %rsi         # Advance data pointer by 4 elements
    subq    $4, %rdi          # Decrement counter by 4
    jmp     .Lvec_loop

.Lscalar_loop:
    testq   %rdi, %rdi
    je      .Ldone
    movq    (%rsi), %rax      # Load single element
    addq    $1, (%rbx,%rax,8) # hist[RAX]++
    addq    $8, %rsi
    decq    %rdi
    jmp     .Lscalar_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size histogram, .-histogram
