    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save n to a temp reg
    movq    %rdi, %r10

    # If n is small (< 8) or not aligned, we can fall back to scalar? 
    # For simplicity we will just do vectorized for general n with masking.
    # Outer loop index i = r11
    xorl    %r11d, %r11d
    movq    %r10, %r12          # r12 = n (row count)
    xorl    %r13d, %r13d        # r13 = i * n offset

outer_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # r14 = address of row in A and B
    movq    %r13, %r14
    shlq    $3, %r14            # offset in bytes
    addq    %rsi, %r14          # A row address
    addq    %r13, %r13
    shlq    $3, %r13
    movq    %r13, %r15
    subq    %r13, %r13          # reset offset? actually we need base offsets:
    # Let's recompute cleanly:
    movq    %r11, %rax
    imulq   %r10, %rax          # i*n
    leaq    (%rsi,%rax,8), %r14 # A row
    leaq    (%rdx,%rax,8), %r15 # B row

    # tmp_i = 0.0, y_i = 0.0
    vxorpd  %ymm2, %ymm2, %ymm2  # sumA = 0 (lower 2 doubles per iteration)
    vxorpd  %ymm3, %ymm3, %ymm3  # sumB = 0
    xorl    %eax, %eax           # j = 0

inner_loop:
    cmpq    %r10, %rax
    jge     .Linner_done

    # Check if we can vectorize 4 doubles at once (need j+4 <= n)
    leaq    4(%rax), %rbx
    cmpq    %r10, %rbx
    jg      .Lscalar_inner

    # Load 4 doubles from A row, x
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r8,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $4, %rax
    jmp     inner_loop

Lscalar_inner:
    # Handle one element at a time
    movsd   (%r14,%rax,8), %xmm4
    movsd   (%r8,%rax,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r15,%rax,8), %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    incq    %rax
    jmp     inner_loop

Linner_done:
    # Horizontal sum of ymm2 and ymm3
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2      # sum of 2 doubles
    vmovddup %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovddup %xmm3, %xmm3

    # now xmm2 = sumA, xmm3 = sumB (each low 64-bit)
    # tmp[i] = sumA
    movsd   %xmm2, (%rcx,%r11,8)

    # y[i] = alpha * sumA + beta * sumB
    vmovsd  %xmm0, %xmm4, %xmm4   # alpha
    vmulsd  %xmm2, %xmm4, %xmm2
    vmovsd  %xmm1, %xmm4, %xmm4   # beta
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movsd   %xmm2, (%r9,%r11,8)

    incq    %r11
    # recompute offset for next row
    imulq   %r10, %r11, %r13
    jmp     outer_loop

Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gesummv, .-gesummv
