    .section .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r13          # r13 = L (base pointer)
    movq    %rdx, %r14          # r14 = x (base pointer)
    movq    %rcx, %rbx          # rbx = y (base pointer)

    # Outer loop: i = 0 to n-1
    xorq    %r12, %r12          # r12 = i

.L_outer_loop:
    cmpq    %r12, %r15
    jge     .L_done

    # len = i + 1
    movq    %r12, %rax
    addq    $1, %rax            # rax = len

    # Row start address: L + i * n * 8
    movq    %r12, %rcx
    imulq   %r15, %rcx          # rcx = i * n
    shlq    $3, %rcx            # rcx = i * n * 8 (byte offset)
    leaq    (%r13, %rcx, 1), %r11  # r11 = &L[i*n] (row start address)

    # Initialize vector accumulator to zero
    xorpd   %xmm0, %xmm0        # xmm0 = 0.0 (vector accumulator for main loop)

    # Initialize scalar remainder accumulator to zero
    xorpd   %xmm5, %xmm5        # xmm5 = 0.0 (scalar remainder accumulator)

    # chunks = len / 4 (number of full 4-element chunks)
    # rem = len % 4
    movq    %rax, %r10
    andq    $-4, %r10           # r10 = chunks * 4 (number of elements in full chunks)
    subq    %r10, %rax          # rax = rem

    # Inner vector loop: process r10/4 chunks of 4 elements
    # j goes from 0 to r10-1 in steps of 4
    xorq    %r9, %r9            # r9 = j (element offset within the row)

.L_inner_vec_loop:
    cmpq    %r10, %r9
    jge     .L_vec_loop_done

    # Load 4 doubles from L at row_start + j*8
    leaq    (%r11, %r9, 8), %r8   # r8 = &L[i*n + j]
    vmovupd %xmm2, (%r8)

    # Load 4 doubles from x at j*8
    leaq    (%r14, %r9, 8), %r8   # r8 = &x[j]
    vmovupd %xmm3, (%r8)

    # Multiply element-wise and add to accumulator
    vmulpd  %xmm2, %xmm3, %xmm3   # xmm3 = xmm2 * xmm3
    vaddpd  %xmm3, %xmm0, %xmm0   # xmm0 += xmm3

    # Next iteration
    addq    $4, %r9
    jmp     .L_inner_vec_loop

.L_vec_loop_done:
    # Process remainder scalarly
    # rax = rem (0, 1, 2, or 3 remaining elements)
    # j starts at r10 (offset in elements)
    movq    %r10, %r9           # r9 = j (starting offset for remainder)

.L_rem_loop:
    cmpq    $0, %rax
    jle     .L_rem_loop_done

    # Load scalar L value at row_start + j*8
    leaq    (%r11, %r9, 8), %r8   # r8 = &L[i*n + j]
    vmovsd  %xmm4, (%r8)

    # Load scalar x value at j*8
    leaq    (%r14, %r9, 8), %r8   # r8 = &x[j]
    vmovsd  %xmm6, (%r8)

    # Multiply and add to accumulator
    vmulsd  %xmm4, %xmm6, %xmm4   # xmm4 = xmm4 * xmm6
    vaddsd  %xmm4, %xmm5, %xmm5   # xmm5 += xmm4

    # Next element
    addq    $1, %r9
    subq    $1, %rax
    jmp     .L_rem_loop

.L_rem_loop_done:
    # Horizontal sum of xmm0 (which has 4 doubles: [a, b, c, d])
    # We need to sum all 4 into a single value

    # xmm0 = [a, b, c, d]
    # We want a + b + c + d

    # First, add [a,b] with [c,d] to get [a+c, b+d, ...]
    # Use shufpd to swap halves: xmm2 = [c, d, a, b]
    vshufpd $0x1, %xmm0, %xmm0, %xmm2   # xmm2 = [c, d, a, b]
    vaddpd  %xmm2, %xmm0, %xmm0         # xmm0 = [a+c, b+d, c+a, d+b]

    # Now sum the two 64-bit values in xmm0[0] and xmm0[2]
    # Use shufpd to bring the high 64-bit of the low 128-bit to low 64-bit
    vshufpd $0x1, %xmm0, %xmm0, %xmm1   # xmm1 = [b+d, b+d, a+c, a+c]
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0[0] = (a+c) + (b+d)

    # Add scalar remainder accumulator
    vaddsd  %xmm5, %xmm0, %xmm0

    # Store result to y[i]
    leaq    (%rbx, %r12, 8), %r8     # r8 = &y[i]
    vmovsd  %xmm0, (%r8)

    # Next outer iteration
    incq    %r12
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size trmv, .-trmv
