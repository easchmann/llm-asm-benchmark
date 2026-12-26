    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r12      # r12 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r13      # r13 = hist (for clearing)
    # rcx will be used as base for accumulation later

    # ---------- Loop 1: Clear histogram ----------
    vpxor   %ymm0, %ymm0, %ymm0    # zero vector

    # Compute nbins / 4 and nbins % 4
    movq    %r14, %rax
    shrq    $2, %rax                # rax = nbins / 4 (number of full vectors)
    movq    %rax, %rbx              # loop counter

    # Bulk clear with 256-bit stores
    testq   %rbx, %rbx
    jz      .Lclear_remainder

.Lclear_vector_loop:
    vmovdqu %ymm0, (%r13)
    addq    $32, %r13
    decq    %rbx
    jnz     .Lclear_vector_loop

.Lclear_remainder:
    # Clear remaining bins (0-3)
    movq    %r14, %rax
    andq    $3, %rax                # rax = nbins % 4
    testq   %rax, %rax
    jz      .Lclear_done

.Lclear_scalar_loop:
    movq    $0, (%r13)
    addq    $8, %r13
    decq    %rax
    jnz     .Lclear_scalar_loop

.Lclear_done:
    # ---------- Loop 2: Accumulate histogram ----------
    # r12 = data pointer
    # r15 = n
    # rcx = hist base (unchanged from function entry)

    # Compute n / 4
    movq    %r15, %rax
    shrq    $2, %rax                # rax = n / 4
    movq    %rax, %rbx              # loop counter

    testq   %rbx, %rbx
    jz      .Laccum_remainder

.Laccum_vector_loop:
    # Load 4 data elements into ymm1
    vmovdqu (%r12), %ymm1

    # Process each element of the vector (extract and increment)
    # Element 0 (bits 0-63)
    vmovq   %xmm1, %r11
    incq    (%rcx, %r11, 8)

    # Element 1 (bits 64-127)
    vpextrq $1, %xmm1, %r11
    incq    (%rcx, %r11, 8)

    # Extract upper 128 bits into xmm2
    vextracti128 $1, %ymm1, %xmm2

    # Element 2 (bits 128-191) - lower 64 bits of xmm2
    vmovq   %xmm2, %r11
    incq    (%rcx, %r11, 8)

    # Element 3 (bits 192-255) - upper 64 bits of xmm2
    vpextrq $1, %xmm2, %r11
    incq    (%rcx, %r11, 8)

    # Advance data pointer by 32 bytes (4 longs)
    addq    $32, %r12

    decq    %rbx
    jnz     .Laccum_vector_loop

.Laccum_remainder:
    # Handle remaining data elements (0-3)
    movq    %r15, %rax
    andq    $3, %rax                # rax = n % 4

    testq   %rax, %rax
    jz      .Laccum_done

.Laccum_scalar_loop:
    movq    (%r12), %r11            # load data element
    incq    (%rcx, %r11, 8)         # increment hist[data[i]]
    addq    $8, %r12
    decq    %rax
    jnz     .Laccum_scalar_loop

.Laccum_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
