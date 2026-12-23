.text
.globl histogram
.type histogram, @function

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original arguments
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r14        # r14 = data pointer
    movq %rdx, %r13        # r13 = nbins
    movq %rcx, %r15        # r15 = hist pointer

    # ---------- Zero the histogram ----------
    movq %r13, %rax
    shrq $3, %rax          # rax = nbins / 8 (number of full AVX2 groups)
    movq %rax, %rbx        # rbx = loop counter for full groups

    testq %rbx, %rbx
    jz   .Lzero_rem        # if no full groups, skip AVX loop

    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = all zeros
    movq %r15, %r9         # r9 = current hist pointer

.Lzero_full:
    vmovdqu %ymm0, (%r9)
    addq $32, %r9
    decq %rbx
    jnz  .Lzero_full

.Lzero_rem:
    movq %r13, %rax
    andq $7, %rax          # rax = nbins % 8
    testq %rax, %rax
    jz   .Lzero_done

    movq %r15, %r9
    movq %rax, %rbx        # rbx = loop counter for remainder

.Lzero_scalar:
    movq $0, (%r9)
    addq $8, %r9
    decq %rbx
    jnz  .Lzero_scalar

.Lzero_done:

    # ---------- Counting loop (unrolled by 4) ----------
    movq %r12, %rax
    shrq $2, %rax          # rax = n / 4
    movq %rax, %rbx        # rbx = loop counter for full groups

    testq %rbx, %rbx
    jz   .Lcount_rem

    movq %r14, %r9         # r9 = current data pointer

.Lcount_unrolled:
    movq (%r9), %rax
    movq 8(%r9), %r8
    movq 16(%r9), %r10
    movq 24(%r9), %r11

    incq (%r15, %rax, 8)
    incq (%r15, %r8, 8)
    incq (%r15, %r10, 8)
    incq (%r15, %r11, 8)

    addq $32, %r9
    decq %rbx
    jnz  .Lcount_unrolled

.Lcount_rem:
    movq %r12, %rax
    andq $3, %rax          # rax = n % 4
    testq %rax, %rax
    jz   .Lcount_done

    movq %r14, %r9
    movq %rax, %rbx        # rbx = loop counter for remainder

.Lcount_scalar:
    movq (%r9), %rax
    incq (%r15, %rax, 8)
    addq $8, %r9
    decq %rbx
    jnz  .Lcount_scalar

.Lcount_done:

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size histogram, .-histogram
