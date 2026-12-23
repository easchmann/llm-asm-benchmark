    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save callee-saved registers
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

    # Move arguments to callee-saved or dedicated registers
    movq    %rdi, %rbp        # %rbp = n
    movsd   %xmm0, %xmm6      # %xmm6 = alpha
    movsd   %xmm1, %xmm7      # %xmm7 = beta
    movq    %rsi, %r12        # %r12 = A base
    movq    %rdx, %r13        # %r13 = B base
    movq    %rcx, %r14        # %r14 = tmp base
    movq    %r8,  %r10        # %r10 = x base
    movq    %r9,  %r15        # %r15 = y base

    # Outer loop: for i = 0 to n-1
    xorq    %r11, %r11        # i = 0

.Louter:
    cmpq    %r11, %rbp
    jge     .Ldone_outer

    # Compute i * n * 8 (byte offset for row i)
    movq    %r11, %rax
    imulq   %rbp, %rax        # %rax = i * n
    shlq    $3, %rax          # %rax = i * n * 8

    # %rbx = i * n * 8
    movq    %rax, %rbx

    # Initialize accumulators for this row
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0 (accumulator for A*x)
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = 0 (accumulator for B*x)

    # Inner loop: compute dot product of row i with x
    # Process 4 doubles at a time using AVX2
    xorq    %rdx, %rdx          # j = 0 (element index)

    # Number of full groups of 4
    movq    %rbp, %rax
    shrq    $2, %rax            # %rax = n / 4
    movq    %rax, %rcx          # %rcx = number of full groups

.Linner_vec:
    testq   %rcx, %rcx
    jle     .Linner_tail

    # Byte offset = j * 8
    movq    %rdx, %rax
    shlq    $3, %rax            # %rax = j * 8

    # Load A[i][j..j+3]
    # Address = A_base + i*n*8 + j*8 = %r12 + %rbx + %rax
    # We need: %r12 + (%rbx + %rax)
    # Use: lea to compute sum, then load
    # But we can use: vmovupd %ymm2, (%r12, %rbx, 1) with %rax added?
    # No, we need %r12 + %rbx + %rax
    # Let's add %rax to %rbx temporarily? No, we need %rbx preserved.
    # Use: %r8 = %rbx + %rax, then load from %r12, %r8
    # But %r8 is x base. We moved x to %r10. So %r8 is free?
    # Actually, %r8 was originally x, but we moved x to %r10. So %r8 is free.
    # Wait, we used %r8 earlier for n*8? No, we changed that.
    # Let's use %r9 which is free (was y, moved to %r15)
    addq    %rbx, %rax          # %rax = i*n*8 + j*8

    vmovupd %ymm2, (%r12, %rax, 1)   # A[i][j..j+3]
    vmovupd %ymm3, (%r13, %rax, 1)   # B[i][j..j+3]
    vmovupd %ymm4, (%r10, %rdx, 8)   # x[j..j+3] (rdx is element index, scale 8)

    # Multiply and accumulate
    vpmulld # placeholder - wrong, use vmulpd
    vmulpd  %ymm5, %ymm2, %ymm4
    vaddpd  %ymm0, %ymm0, %ymm5
    vmulpd  %ymm8, %ymm3, %ymm4
    vaddpd  %ymm1, %ymm1, %ymm8

    # j += 4
    addq    $4, %rdx
    decq    %rcx
    jmp     .Linner_vec

.Linner_tail:
    # Process remaining 1-3 elements
.Ltail_loop:
    cmpq    %rdx, %rbp
    jge     .Lend_inner

    # j = %rdx
    # Byte offset = j * 8
    movq    %rdx, %rax
    shlq    $3, %rax            # %rax = j * 8
    addq    %rbx, %rax          # %rax = i*n*8 + j*8

    # Load A[i][j]
    movsd   %xmm8, (%r12, %rax, 1)
    # Load B[i][j]
    movsd   %xmm9, (%r13, %rax, 1)
    # Load x[j]
    movsd   %xmm10, (%r10, %rdx, 8)

    # tmp_acc += A[i][j] * x[j]
    mulsd   %xmm8, %xmm10       # xmm8 = A * x
    vextractf128 %xmm11, %ymm0, 0
    addsd   %xmm11, %xmm8
    vinsertf128 %ymm0, %xmm11, 0

    # y_acc += B[i][j] * x[j]
    mulsd   %xmm9, %xmm10       # xmm9 = B * x
    vextractf128 %xmm11, %ymm1, 0
    addsd   %xmm11, %xmm9
    vinsertf128 %ymm1, %xmm11, 0

    incq    %rdx
    jmp     .Ltail_loop

.Lend_inner:
    # Horizontal sum of ymm0 to get tmp[i]
    vextractf128 %xmm8, %ymm0, 0
    vextractf128 %xmm9, %ymm0, 1
    vaddpd     %xmm8, %xmm8, %xmm9
    # Now xmm8 = [a0+a2, a1+a3]
    vshufpd    %xmm9, %xmm8, 0x11   # xmm9 = [a1+a3, a0+a2]
    vaddpd     %xmm8, %xmm8, %xmm9   # xmm8 = [a0+a1+a2+a3, a0+a1+a2+a3]
    # xmm8 lower 64 bits = sum for A*x

    # Store tmp[i]
    # tmp_i = tmp_base + i*8
    movq    %r11, %rax
    shlq    $3, %rax
    movsd   %xmm8, (%r14, %rax, 1)

    # Horizontal sum of ymm1 to get y_partial
    vextractf128 %xmm9, %ymm1, 0
    vextractf128 %xmm10, %ymm1, 1
    vaddpd     %xmm9, %xmm9, %xmm10
    vshufpd    %xmm10, %xmm9, 0x11
    vaddpd     %xmm9, %xmm9, %xmm10
    # xmm9 lower 64 bits = sum for B*x

    # y[i] = alpha * tmp[i] + beta * y_partial
    movsd   %xmm8, %xmm11       # xmm11 = tmp_val
    mulsd   %xmm11, %xmm6       # xmm11 = alpha * tmp_val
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
