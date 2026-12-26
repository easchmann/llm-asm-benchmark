    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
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
    movq    %rsi, %r11              # r11 = L

    # Initialize x base pointer
    movq    %rdx, %r12              # r12 = x

    # Initialize y base pointer
    movq    %rcx, %r13              # r13 = y

    # Outer loop over rows i = 0 .. n-1
    xorq    %r8, %r8                # i = 0
outer_loop:
    cmpq    %rdi, %r8
    jge     outer_done

    # r11 currently points to row i start (updated per iteration)
    # We'll accumulate in xmm0 (scalar) or ymm0 (vector)
    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0.0

    # Determine vector loop count: j = 0; while (j + 3 <= i) j += 4
    xorq    %r9, %r9                # j = 0
    movq    %r8, %rax               # limit = i
    addq    $3, %rax                # limit = i + 3
vector_loop:
    cmpq    %rax, %r9
    jg      vector_done

    # Process 4 columns: j, j+1, j+2, j+3
    # Load L[i][j..j+3] unaligned -> ymm1
    vmovupd (%r11,%r9,8), %ymm1     # L + i*stride + j*8
    # Load x[j..j+3] unaligned -> ymm2
    vmovupd (%r12,%r9,8), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     vector_loop

vector_done:
    # Horizontal sum of ymm0 into xmm0 scalar
    # Combine high/low 128-bit lanes
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low+high
    # Now xmm0 has 2 doubles, combine them
    vunpckhpd %xmm0, %xmm0, %xmm1   # copy high double
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum

    # Now scalar tail: process remaining j from (i//4)*4 to i
    # Compute start = j (which is already vector_done point)
    movq    %r9, %r14               # r14 = start = j after vector loop

tail_loop:
    cmpq    %r8, %r14               # compare to i
    jg      tail_done

    # Load scalar L[i][j] and x[j]
    movsd   (%r11,%r14,8), %xmm1
    movsd   (%r12,%r14,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r14
    jmp     tail_loop

tail_done:
    # Store result to y[i]
    movsd   %xmm0, (%r13,%r8,8)

    # Advance row pointer: r11 += stride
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
