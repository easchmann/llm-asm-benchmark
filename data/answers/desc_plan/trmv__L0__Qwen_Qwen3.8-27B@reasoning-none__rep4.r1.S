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
    pushq   %rcx        # save y pointer (rcx)

    # Arguments:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y (saved)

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
    vzeroaps %ymm0              # ymm0 = 0.0 (vector accumulator)
    vzeroaps %ymm1              # ymm1 = 0.0 (second vector accumulator for horizontal sum)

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
    vmovupd %ymm2, (%r8)

    # Load 4 doubles from x at j*8
    leaq    (%r14, %r9, 8), %r8   # r8 = &x[j]
    vmovupd %ymm3, (%r8)

    # Multiply element-wise and add to accumulator
    vfmadd213pd %ymm3, %ymm2, %ymm0  # ymm0 += ymm3 * ymm2

    # Next iteration
    addq    $4, %r9
    jmp     .L_inner_vec_loop

.L_vec_loop_done:
    # Process remainder scalarly
    # rax = rem (0, 1, 2, or 3 remaining elements)
    # j starts at r10 (offset in elements)
    movq    %r10, %r9           # r9 = j (starting offset for remainder)

.L_rem_loop:
    cmpq    %r10, %rax          # Compare rem count with 0
    jle     .L_rem_loop_done

    # Load scalar L value at row_start + j*8
    leaq    (%r11, %r9, 8), %r8   # r8 = &L[i*n + j]
    vmovsd  %xmm4, (%r8)

    # Load scalar x value at j*8
    leaq    (%r14, %r9, 8), %r8   # r8 = &x[j]
    vmovsd  %xmm5, (%r8)

    # Multiply and add to accumulator
    vfmulsd %xmm4, %xmm5, %xmm4   # xmm4 = xmm4 * xmm5
    vaddsd  %xmm4, %xmm0, %xmm0   # xmm0[0] += xmm4

    # Next element
    addq    $1, %r9
    subq    $1, %rax
    jmp     .L_rem_loop

.L_rem_loop_done:
    # Horizontal sum of ymm0
    # ymm0 has 4 doubles: [a, b, c, d]
    # We need to sum all 4 into xmm0[0]

    # Get high 128 bits: xmm2 = [c, d]
    vextractf128 %xmm2, %ymm0, 1

    # Get low 128 bits: xmm3 = [a, b]
    vmovlpd    %xmm3, %ymm0

    # Add high and low: xmm3 += xmm2 -> [a+c, b+d]
    vaddpd     %xmm2, %xmm3, %xmm3

    # Now xmm3 = [a+c, b+d], need to sum these two
    # Get high 64 bits of xmm3 into xmm2
    vpermilpd  $0x55, %xmm3, %xmm2   # xmm2 = [b+d, a+c]
    vaddsd     %xmm2, %xmm3, %xmm3   # xmm3[0] = (a+c) + (b+d) = a+b+c+d

    # Add scalar remainder accumulator (which is in xmm0[0])
    vaddsd     %xmm0, %xmm3, %xmm3

    # Store result to y[i]
    leaq    (%rbx, %r12, 8), %r8     # r8 = &y[i]
    vmovsd  %xmm3, (%r8)

    # Next outer iteration
    incq    %r12
    jmp     .L_outer_loop

.L_done:
    # Restore y pointer (pop rcx)
    popq    %rcx

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    vzeroupper
    ret

    .size trmv, .-trmv
