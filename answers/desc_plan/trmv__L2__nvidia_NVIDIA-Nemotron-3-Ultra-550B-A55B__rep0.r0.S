.section .text
.align 16
.globl trmv
.type trmv, @function

trmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved registers
    movq    %rcx, %r12          # R12 = y (output base)
    movq    %rdx, %r13          # R13 = x (input vector base)
    movq    %rsi, %r14          # R14 = L (matrix base)
    movq    %rdi, %r15          # R15 = n (dimension)

    # Compute row stride in bytes: n * 8
    leaq    (%r15,%r15,3), %r10 # R10 = n * 4
    shlq    $1, %r10            # R10 = n * 8

    # Initialize outer loop index and current row pointer
    xorq    %rbx, %rbx          # RBX = i = 0
    movq    %r14, %rdi          # RDI = L + i*n (current row start)

.outer_loop:
    cmpq    %r15, %rbx
    jge     .epilogue           # if i >= n, exit

    # Inner loop setup
    movq    %rdi, %rsi          # RSI = pointer into current row of L
    movq    %r13, %rdx          # RDX = pointer into x
    vxorpd  %ymm0, %ymm0, %ymm0 # YMM0 = 0 (vector accumulator)

    # Number of elements in this row = i + 1
    leaq    1(%rbx), %r8        # R8 = i + 1 (limit)
    shrq    $2, %r8             # R8 = limit / 4 (vector iteration count)
    andq    $3, %rbx            # RBX = limit % 3? Wait, need limit & 3 for remainder.
    # Actually we need remainder = (i+1) & 3. Let's compute properly.
    # We have limit in a temporary. Better: use R9 for remainder.
    # Let's redo: limit = RBX + 1. R8 = limit >> 2, R9 = limit & 3.
    # But we already incremented RBX? No, RBX is still i. We used leaq 1(%rbx), %r8.
    # Now %r8 holds limit. We can compute remainder from %r8.
    movq    %r8, %r9
    andq    $3, %r9             # R9 = limit & 3 (remainder 0-3)
    shrq    $2, %r8             # R8 = limit >> 2 (vector count)

    testq   %r8, %r8
    jz      .scalar_loop        # skip vector loop if count == 0

.vector_loop:
    vmovupd (%rsi), %ymm1       # load 4 doubles from L
    vmovupd (%rdx), %ymm2       # load 4 doubles from x
    vfmadd231pd %ymm1, %ymm2, %ymm0  # YMM0 += YMM1 * YMM2 (FMA)
    addq    $32, %rsi           # advance L pointer by 4*8 = 32 bytes
    addq    $32, %rdx           # advance x pointer by 32 bytes
    decq    %r8
    jnz     .vector_loop

    # Horizontal reduction of YMM0 to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1   # XMM1 = high 128 bits of YMM0
    vaddpd       %xmm1, %xmm0, %xmm0 # XMM0 = low + high
    vhaddpd      %xmm0, %xmm0, %xmm0 # XMM0[63:0] = sum of all 4 elements

.scalar_loop:
    testq   %r9, %r9
    jz      .store_result
    movsd   (%rsi), %xmm1       # load L element
    mulsd   (%rdx), %xmm1       # multiply by x element
    addsd   %xmm1, %xmm0        # accumulate into XMM0 (low 64 bits)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .scalar_loop

.store_result:
    movsd   %xmm0, (%r12,%rbx,8)  # y[i] = dot product

    # Advance to next row
    addq    %r10, %rdi          # RDI += n*8 (next row start)
    incq    %rbx                # i++
    jmp     .outer_loop

.epilogue:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
