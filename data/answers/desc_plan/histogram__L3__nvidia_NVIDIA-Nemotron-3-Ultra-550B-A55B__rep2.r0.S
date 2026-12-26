.globl histogram
.type histogram, @function
histogram:
    # Prologue: allocate 32 bytes on stack for YMM spill (maintains 16-byte alignment)
    subq    $32, %rsp

    # ============================================================
    # Step 1: Zero the histogram array (hist[0..nbins-1] = 0)
    # ============================================================
    # RCX = hist base (preserve for step 2)
    # R8  = running pointer for zeroing
    # R9  = remaining bins counter (from RDX = nbins)
    # YMM0 = zero vector

    vxorpd  %ymm0, %ymm0, %ymm0       # YMM0 = 0
    movq    %rcx, %r8                 # R8 = hist pointer
    movq    %rdx, %r9                 # R9 = nbins

zero_vector_loop:
    cmpq    $4, %r9
    jl      zero_scalar_remainder
    vmovdqu %ymm0, (%r8)              # store 4 zeros (32 bytes)
    addq    $32, %r8                  # advance by 4 * 8 bytes
    subq    $4, %r9
    jmp     zero_vector_loop

zero_scalar_remainder:
    testq   %r9, %r9
    jz      zero_done
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     zero_scalar_remainder

zero_done:

    # ============================================================
    # Step 2: Count occurrences in data
    # ============================================================
    # RDI = remaining count (n)
    # RSI = running data pointer
    # RCX = hist base (unchanged)
    # RAX = temporary for extracted element
    # Stack slot at 0(%rsp) used to spill YMM0

count_vector_loop:
    cmpq    $4, %rdi
    jl      count_scalar_remainder
    vmovdqu (%rsi), %ymm0             # load 4 elements from data
    vmovdqu %ymm0, (%rsp)             # spill to stack for scalar extraction

    # Element 0
    movq    (%rsp), %rax
    incq    (%rcx, %rax, 8)

    # Element 1
    movq    8(%rsp), %rax
    incq    (%rcx, %rax, 8)

    # Element 2
    movq    16(%rsp), %rax
    incq    (%rcx, %rax, 8)

    # Element 3
    movq    24(%rsp), %rax
    incq    (%rcx, %rax, 8)

    addq    $32, %rsi                 # advance data pointer by 4 * 8 bytes
    subq    $4, %rdi
    jmp     count_vector_loop

count_scalar_remainder:
    testq   %rdi, %rdi
    jz      done
    movq    (%rsi), %rax
    incq    (%rcx, %rax, 8)
    addq    $8, %rsi
    decq    %rdi
    jnz     count_scalar_remainder

done:
    # Epilogue
    addq    $32, %rsp
    ret

.size histogram, .-histogram
