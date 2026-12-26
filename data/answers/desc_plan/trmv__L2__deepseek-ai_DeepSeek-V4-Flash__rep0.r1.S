    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers we use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    # Compute stride in bytes = n * 8
    movq    %rdi, %r10
    shlq    $3, %r10                # r10 = n * 8

    # Initialize row pointer to L
    movq    %rsi, %r11              # r11 = L (current row start)

    # x and y base pointers
    movq    %rdx, %r12              # r12 = x base
    movq    %rcx, %r13              # r13 = y base

    # Outer loop over rows i = 0 .. n-1
    xorq    %r8, %r8                # i = 0
outer_loop:
    cmpq    %rdi, %r8
    jge     outer_done

    # acc = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator for AVX2 part
    vxorpd  %xmm3, %xmm3, %xmm3    # scalar accumulator for tail (as double)

    # j = 0
    xorq    %r9, %r9

    # Determine vector loop bound: while (j + 3 <= i) j += 4
    # That is: j <= i - 3
    movq    %r8, %rax               # rax = i
    subq    $3, %rax                # rax = i - 3

vector_loop:
    cmpq    %rax, %r9
    jg      vector_done

    # Process 4 columns: j, j+1, j+2, j+3
    vmovupd (%r11,%r9,8), %ymm1     # L[i][j..j+3]
    vmovupd (%r12,%r9,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     vector_loop

vector_done:
    # Horizontal sum ymm0 -> scalar in xmm4
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low+high (2 doubles)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = high double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm4     # xmm4 = total from vector part

    # Add vector result to scalar accumulator
    vaddsd  %xmm4, %xmm3, %xmm3

    # Tail: process remaining j from current r9 up to i (inclusive)
    movq    %r9, %r14               # r14 = j after vector loop

tail_loop:
    cmpq    %r8, %r14
    jg      tail_done

    movsd   (%r11,%r14,8), %xmm1    # L[i][j]
    movsd   (%r12,%r14,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3

    incq    %r14
    jmp     tail_loop

tail_done:
    # Store result y[i] from scalar accumulator
    movsd   %xmm3, (%r13,%r8,8)

    # Advance row pointer by stride
    addq    %r10, %r11

    # Increment i
    incq    %r8
    jmp     outer_loop

outer_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret
    .size trmv, .-trmv
