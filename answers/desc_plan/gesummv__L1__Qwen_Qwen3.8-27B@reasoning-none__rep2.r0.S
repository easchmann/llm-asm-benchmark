    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi = A
    #   %rdx = B
    #   %rcx = tmp
    #   %r8 = x
    #   %r9 = y

    movq    %rdi, %rbp      # n
    movsd   %xmm0, %xmm6    # alpha
    movsd   %xmm1, %xmm7    # beta
    movq    %rsi, %r12      # A base
    movq    %rdx, %r13      # B base
    movq    %rcx, %r14      # tmp base
    movq    %r9,  %r15      # y base
    movq    %r8,  %r10      # x base

    xorq    %r11, %r11      # i = 0

.Louter:
    cmpq    %r11, %rbp
    jge     .Ldone_outer

    # Compute i*n
    movq    %r11, %rax
    imulq   %rbp, %rax      # %rax = i * n

    # Compute i*n*8
    leaq    (%rax, %rax, 7), %rax   # %rax = i * n * 8

    # Pointers:
    #   A_row = %r12 + %rax
    #   B_row = %r13 + %rax
    #   tmp_i = %r14 + i*8
    #   y_i   = %r15 + i*8
    movq    %r11, %rcx
    shlq    $3, %rcx        # %rcx = i * 8

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # Inner loop: j = 0 to n-1
    # We'll process 4 doubles at a time using AVX2.
    # j is in %rdx (in elements)
    xorq    %rdx, %rdx      # j = 0

    # Precompute n*8 for loop bound (in bytes)
    movq    %rbp, %r8
    shlq    $3, %r8         # %r8 = n * 8

    # We'll use %r8 as the byte counter for the inner loop.
    # Actually, let's use j in elements and compute byte offset = j*8.
    # Let me use:
    #   %rdx = j (in elements)
    #   Byte offset = %rdx * 8
    #   We'll increment %rdx by 4 each iteration.
    #
    # Loop while j < n:
    #   If n - j >= 4, process 4 elements.
    #   Else, process the remaining 1-3 elements.
    #
    # Let's split into a vector loop and a scalar tail.

    # Vector loop: process 4 elements at a time
    # full = n >> 2
    # rem = n & 3
    movq    %rbp, %rax
    shrq    $2, %rax        # %rax = n >> 2 (number of full 4-element groups)
    movq    %rax, %rcx      # %rcx = full

.Linner_vec:
    testq   %rcx, %rcx
    jle     .Linner_tail

    # For this group of 4 elements starting at j:
    #   byte_offset = j * 8
    movq    %rdx, %rax
    shlq    $3, %rax        # %rax = j * 8

    # Load A[i][j..j+3], B[i][j..j+3], x[j..j+3]
    # A[i][j+k] is at %r12 + (i*n + j + k)*8 = %r12 + i*n*8 + (j+k)*8
    # We have i*n*8 in... we don't have it anymore. Let me recompute or store.
    # I need to recompute i*n*8. Let me store it.
    # Actually, I should have stored i*n*8 in a reg. Let me use %rbx.
    #
    # I'll restructure: at the start of the outer loop, compute i*n*8 and store in %rbx.
    #
    # Let me fix this by recomputing i*n*8 here:
    movq    %r11, %rax
    imulq   %rbp, %rax
    leaq    (%rax, %rax, 7), %rax   # %rax = i*n*8
    movq    %rax, %rbx               # %rbx = i*n*8

    # Now:
    #   A row start = %r12 + %rbx
    #   B row start = %r13 + %rbx
    #   x start = %r10
    #
    # Byte offset within row = j*8
    movq    %rdx, %rax
    shlq    $3, %rax        # %rax = j * 8

    # Load 4 doubles from A
    vmovupd   %ymm2, (%r12, %rbx, %rax, 1)   # Syntax error: can't have three regs like this.
    # Correct syntax: vmovupd %ymm2, offset(base, index, scale)
    # But we want: address = %r12 + %rbx + %rax
    # We can do: leaq (%r12, %rbx, 1), %rdx  but %rdx is j.
    # Let me use:
    #   %rax = %rbx + j*8
    addq    %rbx, %rax      # %rax = i*n*8 + j*8

    vmovupd   %ymm2, (%r12, %rax, 1)
    vmovupd   %ymm3, (%r13, %rax, 1)
    vmovupd   %ymm4, (%r10, %rdx, 8)   # x[j..j+3] at %r10 + j*8, but %rdx is j (elements), so %r10 + %rdx*8

    # Multiply and accumulate
    v32mulpd  %ymm5, %ymm2, %ymm4
    v32addpd  %ymm0, %ymm0, %ymm5
    v32mulpd  %ymm6, %ymm3, %ymm4     # Oops, %ymm6 is alpha! Let me use a different reg.
    # I need to not use %ymm6 and %ymm7 for alpha/beta in the inner loop.
    # Let me use %ymm8 and %ymm9 for temporaries.

    v32mulpd  %ymm8, %ymm2, %ymm4
    v32addpd  %ymm0, %ymm0, %ymm8
    v32mulpd  %ymm9, %ymm3, %ymm4
    v32addpd  %ymm1, %ymm1, %ymm9

    # j += 4
    addq    $4, %rdx
    decq    %rcx
    jmp     .Linner_vec

.Linner_tail:
    # Process remaining elements (1 to 3)
    # j is in %rdx, n is in %rbp
    # Process one at a time
.Ltail_loop:
    cmpq    %rdx, %rbp
    jge     .Lend_inner

    # j = %rdx
    # byte_offset = j * 8
    movq    %rdx, %rax
    shlq    $3, %rax        # %rax = j * 8

    # Recompute i*n*8 if needed... we have %rbx from before, but we might have overwritten it.
    # Let me recompute i*n*8:
    movq    %r11, %rcx
    imulq   %rbp, %rcx
    leaq    (%rcx, %rcx, 7), %rcx   # %rcx = i*n*8

    # Load A[i][j], B[i][j], x[j]
    movsd   %xmm8, (%r12, %rcx, %rax, 1)   # Syntax error again.
    # Let me do:
    addq    %rcx, %rax      # %rax = i*n*8 + j*8
    movsd   %xmm8, (%r12, %rax, 1)
    movsd   %xmm9, (%r13, %rax, 1)
    movsd   %xmm10, (%r10, %rdx, 8)

    # tmp_acc += A*x
    mulsd   %xmm8, %xmm10
    # Add to ymm0 (lower 64 bits)
    vextractf128 %xmm11, %ymm0, 0
    addsd   %xmm11, %xmm8
    vinsertf128 %ymm0, %xmm11, 0

    # y_acc += B*x
    mulsd   %xmm9, %xmm10
    vextractf128 %xmm11, %ymm1, 0
    addsd   %xmm11, %xmm9
    vinsertf128 %ymm1, %xmm11, 0

    incq    %rdx
    jmp     .Ltail_loop

.Lend_inner:
    # Horizontal sum of ymm0 -> tmp[i]
    # Horizontal sum of ymm1 -> y[i]_partial
    #
    # For ymm0:
    vextractf128 %xmm8, %ymm0, 0
    vextractf128 %xmm9, %ymm0, 1
    vaddpd     %xmm8, %xmm8, %xmm9
    vshufpd    %xmm8, %xmm8, 0x44   # This should work: 0x44 in binary is 0100 0100, which means
    # Actually, vshufpd immediate: bits [1:0] select for dest[0], bits [3:2] for dest[1]
    # 0x44 = 0100 0100: dest[0] from src[1], dest[1] from src[1]? No.
    # Let me use 0x11 to swap, then add.
    # After vaddpd, xmm8 = [a0+a2, a1+a3]
    # We want to add these two.
    vshufpd    %xmm9, %xmm8, 0x11   # xmm9 = [a1+a3, a0+a2]
    vaddpd     %xmm8, %xmm8, %xmm9   # xmm8 = [a0+a1+a2+a3, a0+a1+a2+a3]
    # Now xmm8 has the sum in both lanes. We'll use the lower 64 bits.

    # Store tmp[i]
    # tmp_i = %r14 + i*8
    movq    %r11, %rax
    shlq    $3, %rax
    movsd   %xmm8, (%r14, %rax, 1)

    # For ymm1:
    vextractf128 %xmm9, %ymm1, 0
    vextractf128 %xmm10, %ymm1, 1
    vaddpd     %xmm9, %xmm9, %xmm10
    vshufpd    %xmm10, %xmm9, 0x11
    vaddpd     %xmm9, %xmm9, %xmm10
    # xmm9 = [b0+b1+b2+b3, b0+b1+b2+b3]

    # y[i] = alpha * tmp[i] + beta * y_partial
    # tmp[i] is in xmm8 (lower 64 bits)
    # y_partial is in xmm9 (lower 64 bits)
    movsd   %xmm8, %xmm11       # tmp_val
    mulsd   %xmm11, %xmm6       # alpha * tmp_val  (%xmm6 = alpha)
    mulsd   %xmm9, %xmm7        # beta * y_partial  (%xmm7 = beta)
    addsd   %xmm11, %xmm9       # Wait, I need to add them properly.
    # Let me do:
    movsd   %xmm8, %xmm11
    mulsd   %xmm11, %xmm6       # xmm11 = alpha * tmp
    mulsd   %xmm9, %xmm7        # xmm9 = beta * y_partial
    addsd   %xmm11, %xmm9       # xmm9 = alpha*tmp + beta*y_partial

    # Store y[i]
    movsd   %xmm9, (%r15, %rax, 1)   # %rax still has i*8

    # i++
    incq    %r11
    jmp     .Louter

.Ldone_outer:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gesummv, . - gesummv
    .section .note.GNU-stack, "", @progbits
