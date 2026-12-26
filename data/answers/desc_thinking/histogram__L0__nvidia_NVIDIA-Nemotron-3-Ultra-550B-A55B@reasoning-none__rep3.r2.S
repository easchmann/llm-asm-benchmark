.globl histogram
.text
histogram:
    # System V AMD64 ABI arguments:
    # rdi = n (number of elements)
    # rsi = data (input array)
    # rdx = nbins (number of bins)
    # rcx = hist (output histogram array)

    # Save callee-saved registers used for loop-invariant pointers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve arguments in callee-saved registers
    movq %rdx, %r12        # r12 = nbins
    movq %rcx, %r13        # r13 = hist (base pointer)
    movq %rsi, %r14        # r14 = data (base pointer)
    movq %rdi, %r15        # r15 = n (element count)

    # --- Initialize histogram to zero ---
    # Use 256-bit stores (4 x 64-bit elements per instruction)
    vpxor %ymm0, %ymm0, %ymm0
    movq %r13, %rdi        # rdi = hist pointer for init
    movq %r12, %rcx        # rcx = nbins remaining

.Linit_loop:
    cmpq $4, %rcx
    jl .Linit_scalar
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .Linit_loop

.Linit_scalar:
    testq %rcx, %rcx
    je .Linit_done
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Linit_scalar

.Linit_done:
    # --- Vectorized Histogram Computation ---
    # Process 8 elements per iteration (2 x 256-bit loads)
    movq %r14, %rsi        # rsi = current data pointer
    movq %r15, %rcx        # rcx = remaining element count (n)
    movq %r13, %r8         # r8 = hist base pointer (use caller-saved r8)
    # r12 = nbins (bounds check omitted per problem constraints)

    testq %rcx, %rcx
    je .Lcompute_done

.Lcompute_loop:
    cmpq $8, %rcx
    jl .Lcompute_scalar

    # Load 8 data values (64 bytes total)
    vmovdqu (%rsi), %ymm0      # data[0..3]
    vmovdqu 32(%rsi), %ymm1    # data[4..7]

    # Extract 8 indices into caller-saved registers (rax, rcx, rdx, rsi, r8, r9, r10, r11)
    # Note: rsi (data ptr) and rcx (count) are overwritten here but reloaded/updated below.
    vmovq %xmm0, %rax          # data[0]
    vpextrq $1, %xmm0, %rdx    # data[1]
    vpextrq $2, %xmm0, %rsi    # data[2]
    vpextrq $3, %xmm0, %r9     # data[3]
    vmovq %xmm1, %r10          # data[4]
    vpextrq $1, %xmm1, %r11    # data[5]
    vpextrq $2, %xmm1, %r12    # data[6] -> use r12 (callee-saved, safe to clobber temporarily)
    vpextrq $3, %xmm1, %r13    # data[7] -> use r13 (callee-saved, safe to clobber temporarily)

    # Increment histogram bins: hist[index]++
    # Base pointer is in %r8. Scale 8 (sizeof(long)).
    incq (%r8, %rax, 8)
    incq (%r8, %rdx, 8)
    incq (%r8, %rsi, 8)
    incq (%r8, %r9, 8)
    incq (%r8, %r10, 8)
    incq (%r8, %r11, 8)
    incq (%r8, %r12, 8)
    incq (%r8, %r13, 8)

    # Advance pointers and counters for next iteration
    # Restore rsi (data ptr) from r14 and add offset
    leaq 64(%r14), %rsi        # rsi = data + 64 (next 8 elements)
    movq %rsi, %r14            # Update saved data pointer
    subq $8, %rcx              # Decrement count by 8
    jmp .Lcompute_loop

.Lcompute_scalar:
    # Process remaining 0-7 elements
    testq %rcx, %rcx
    je .Lcompute_done

    movq (%r14), %rax          # Load data element
    incq (%r8, %rax, 8)        # Increment histogram bin
    addq $8, %r14              # Advance data pointer
    decq %rcx                  # Decrement count
    jmp .Lcompute_scalar

.Lcompute_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
