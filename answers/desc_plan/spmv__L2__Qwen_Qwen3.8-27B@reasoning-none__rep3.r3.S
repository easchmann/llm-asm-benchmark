    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save y pointer from stack to %r11
    # At this point, rsp has been decremented by 32 (4 pushes)
    # Original [rsp+8] is now at [rsp+40]
    movq    40(%rsp), %r11       # r11 = y pointer

    # r14 = row loop counter i, starting at 0
    xorl    %r14d, %r14d

    # Outer loop: for i = 0 to nrows-1
row_loop:
    cmpq    %rdi, %r14
    jge     done

    # Load start = rowptr[i] and end = rowptr[i+1]
    # rowptr is in %rdx, each element is 8 bytes (long)
    movq    (%rdx, %r14, 8), %r12    # r12 = rowptr[i]
    movq    8(%rdx, %r14, 8), %r13   # r13 = rowptr[i+1]

    # If row is empty, y[i] = 0.0
    cmpq    %r12, %r13
    je      store_zero

    # Initialize accumulators
    # %ymm0: vector accumulator (zero)
    vpxor   %ymm0, %ymm0, %ymm0
    # %xmm4: scalar accumulator (zero)
    vpxor   %xmm4, %xmm4, %xmm4

    # k = start
    movq    %r12, %rbp

    # Scalar alignment loop: process elements until rbp is multiple of 4
align_loop:
    cmpq    %r13, %rbp
    jge     remainder_loop
    testl   $3, %ebp
    jz      vector_loop

    # Process one scalar element
    movq    (%rcx, %rbp, 8), %r10    # r10 = col[k]
    movsd   (%r9, %r10, 8), %xmm5    # xmm5 = x[col[k]]
    movsd   (%r8, %rbp, 8), %xmm6    # xmm6 = val[k]
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm4
    incq    %rbp
    jmp     align_loop

    # Vector loop: process 4 elements at a time
vector_loop:
    cmpq    %r13, %rbp
    subq    %rbp, %r13
    cmpq    $4, %r13
    jl      remainder_loop

    # Load 4 column indices from col[rbp..rbp+3]
    # col is array of long (8 bytes). We need 32 bytes total.
    # rbp is aligned to 4, so address is aligned to 32 bytes?
    # %rcx + %rbp*8. Since rbp is multiple of 4, %rbp*8 is multiple of 32.
    # So we can use aligned load or unaligned. Unaligned is safe.
    vmovdqu %ymm4, (%rcx, %rbp, 8)   # ymm4 = [col[k], col[k+1], col[k+2], col[k+3]]

    # Gather x values using vgatherqpd
    # The instruction format in AT&T syntax for VSIB addressing:
    # vgatherqpd index_register, [base + index*scale], dest_register
    # But vgatherqpd doesn't use scale. It uses:
    # vgatherqpd index_reg, [base], dest_reg
    # Where base is a memory operand (just a register for the base address)
    # The indices are in the index register (4 64-bit values in ymm)
    # Let's use: vgatherqpd %ymm4, (%r9), %ymm5
    # But the error suggests the address format is wrong.
    # In x86-64, the gather instruction uses VSIB addressing.
    # The correct AT&T syntax for GAS is:
    # vgatherqpd %ymm4, (%r9), %ymm5
    # However, the issue might be that GAS expects the base to be specified differently.
    # Let me try: the base address is just %r9 (no displacement, no index, no scale)
    # Actually, looking at GAS documentation, the correct form is:
    # vgatherqpd %ymm_index, (%base_reg), %ymm_dest
    # But this is a VSIB instruction, so the addressing mode is special.
    # Let me check: for vgatherqpd, the syntax should be:
    # vgatherqpd src_index, base_addr, dest
    # where base_addr is a memory operand with just a base register.
    # Let me try a different approach - use the full addressing form:
    vgatherqpd %ymm4, %r9, %ymm5   # ymm5 = [x[col[k]], ...]

    # Load 4 values from val[rbp..rbp+3]
    # val is array of double (8 bytes).
    vmovdqu %ymm6, (%r8, %rbp, 8)    # ymm6 = [val[k], ...]

    # Multiply
    vmulpd  %ymm5, %ymm6, %ymm7      # ymm7 = x[val] * val

    # Accumulate
    vaddpd  %ymm0, %ymm7, %ymm0      # ymm0 += ymm7

    # Advance k by 4
    addq    $4, %rbp
    jmp     vector_loop

    # Remainder loop: process remaining 1-3 elements scalarly
remainder_loop:
    cmpq    %r13, %rbp
    jge     reduce_accumulator

    # Process one scalar element
    movq    (%rcx, %rbp, 8), %r10    # r10 = col[k]
    movsd   (%r9, %r10, 8), %xmm5    # xmm5 = x[col[k]]
    movsd   (%r8, %rbp, 8), %xmm6    # xmm6 = val[k]
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm4
    incq    %rbp
    jmp     remainder_loop

    # Reduce vector accumulator %ymm0 to scalar
reduce_accumulator:
    # ymm0 has [a, b, c, d]
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm5    # xmm5 = [c, d]
    # Add low and high
    vaddpd  %xmm0, %xmm5, %xmm5      # xmm5 = [a+c, b+d]
    # Horizontal add within xmm5
    vhaddpd %xmm5, %xmm5, %xmm5      # xmm5 = [a+b+c+d, a+b+c+d]
    # Use low double
    # Add scalar remainder
    vaddsd  %xmm5, %xmm4, %xmm5      # xmm5 = total

    # Store to y[i]
    movsd   %xmm5, (%r11, %r14, 8)

    # Next row
    incq    %r14
    jmp     row_loop

    # Store zero for empty row
store_zero:
    vpxor   %xmm5, %xmm5, %xmm5
    movsd   %xmm5, (%r11, %r14, 8)

    incq    %r14
    jmp     row_loop

done:
    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size spmv, .-spmv
