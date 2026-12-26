    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbx
    movq    %rdi, %rbx      # n
    movq    %rdx, %r12      # x base
    movq    %rcx, %r14      # y_ptr
    movq    %rsi, %r15      # L base
    movq    %r15, %rax      # L row pointer
    imulq   $8, %rbx, %r13  # step = n * 8
    xorq    %r11, %r11      # i = 0

.Louter:
    cmpq    %rbx, %r11
    jge     .Lend

    # count = i + 1
    leaq    1(%r11), %r10
    movq    %r10, %r9       # vec loop counter (count)

    # We'll use ymm0 for vector accumulation, xmm3 for scalar tail
    vzeroall %ymm0
    vzeroall %xmm3

    # Inner x pointer starts at x base
    movq    %r12, %rdx      # x inner pointer

.Linner_vec:
    cmpq    $8, %r9
    jl      .Linner_tail
    vmovupd (%rax), %ymm1   # L[i][j..j+7]
    vmovupd (%rdx), %ymm2   # x[j..j+7]
    vmulpd  %ymm2, %ymm1, %ymm1  # ymm1 = L_slice * x_slice
    vaddpd  %ymm1, %ymm0, %ymm0  # ymm0 += ymm1
    addq    $64, %rax
    addq    $64, %rdx
    subq    $8, %r9
    jmp     .Linner_vec

.Linner_tail:
    testq   %r9, %r9
    je      .Lfinalize

.Linner_tail_loop:
    movsd   (%rax), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3
    addq    $8, %rax
    addq    $8, %rdx
    decq    %r9
    jnz     .Linner_tail_loop

.Lfinalize:
    # Horizontal sum of ymm0
    # ymm0 = [s0, s1, s2, s3, s4, s5, s6, s7]
    # Step 1: [s0+s1, s2+s3, s4+s5, s6+s7, s0+s1, s2+s3, s4+s5, s6+s7]
    vhaddpd %ymm0, %ymm0, %ymm0
    # Step 2: [s0+s1+s2+s3, s4+s5+s6+s7, s0+s1+s2+s3, s4+s5+s6+s7, ...]
    vhaddpd %ymm0, %ymm0, %ymm0
    # Step 3: [total, total, total, total, ...]
    vhaddpd %ymm0, %ymm0, %ymm0

    # Extract the low double (which now holds the total vector sum)
    vmovsd  %xmm0, %ymm0
    # Now ymm0 has the total in the low double
    # Move to xmm0
    vextractf128 $0, %ymm0, %xmm0

    # Add scalar tail sum
    addsd   %xmm3, %xmm0

    # Store to y[i]
    movsd   %xmm0, (%r14)

    # Advance pointers
    addq    %r13, %r15      # L row pointer for next row
    addq    $8, %r14        # next y
    incq    %r11            # i++
    jmp     .Louter

.Lend:
    popq    %rbx
    ret

    .size trmv, .-trmv
