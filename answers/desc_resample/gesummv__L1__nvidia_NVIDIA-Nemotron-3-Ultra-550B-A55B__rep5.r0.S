.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved register
    pushq   %rbx

    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r10            # r10 = n
    leaq    (%r10,%r10,8), %r11   # r11 = stride = n*8 (bytes per row)
    xorq    %rdi, %rdi            # rdi = i = 0 (row index)

    # Compute vector loop limit in bytes: (n & -4) * 8
    movq    %r10, %rbx
    andq    $-4, %rbx
    shlq    $3, %rbx              # rbx = vector_limit_bytes

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd    %xmm0, %ymm2  # ymm2 = alpha
    vbroadcastsd    %xmm1, %ymm3  # ymm3 = beta

.outer_loop:
    # Initialize accumulators for dot products
    vxorpd  %ymm4, %ymm4, %ymm4   # ymm4 = sum(A_i * x)
    vxorpd  %ymm5, %ymm5, %ymm5   # ymm5 = sum(B_i * x)
    xorq    %rax, %rax            # rax = byte offset = 0

.vector_loop:
    cmpq    %rbx, %rax
    jge     .vector_done

    # Load 4 doubles from A, B, and x
    vmovupd (%rsi,%rax), %ymm6    # A row elements
    vmovupd (%rdx,%rax), %ymm7    # B row elements
    vmovupd (%r8,%rax),  %ymm8    # x elements

    # Multiply and accumulate
    vmulpd  %ymm8, %ymm6, %ymm6   # A * x
    vmulpd  %ymm8, %ymm7, %ymm7   # B * x
    vaddpd  %ymm6, %ymm4, %ymm4   # accumulate A
    vaddpd  %ymm7, %ymm5, %ymm5   # accumulate B

    addq    $32, %rax             # advance by 4 doubles (32 bytes)
    jmp     .vector_loop

.vector_done:
    # Horizontal sum of ymm4 -> xmm4 (tmp_i)
    vhaddpd     %ymm4, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd      %xmm6, %xmm4, %xmm4

    # Horizontal sum of ymm5 -> xmm5 (y_i)
    vhaddpd     %ymm5, %ymm5, %ymm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd      %xmm6, %xmm5, %xmm5

    # Scalar remainder loop
    sarq    $3, %rax              # rax = number of elements processed (multiple of 4)
.scalar_loop:
    cmpq    %r10, %rax
    jge     .scalar_done

    vmovsd  (%rsi,%rax,8), %xmm6  # A[i][j]
    vmovsd  (%rdx,%rax,8), %xmm7  # B[i][j]
    vmovsd  (%r8,%rax,8),  %xmm8  # x[j]
    vmulsd  %xmm8, %xmm6, %xmm6   # A * x
    vmulsd  %xmm8, %xmm7, %xmm7   # B * x
    vaddsd  %xmm6, %xmm4, %xmm4   # accumulate tmp_i
    vaddsd  %xmm7, %xmm5, %xmm5   # accumulate y_i
    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    # Store tmp[i] = tmp_i
    vmovsd  %xmm4, (%rcx,%rdi,8)

    # Compute y[i] = alpha * tmp_i + beta * y_i
    vmulsd  %xmm2, %xmm4, %xmm4   # alpha * tmp_i (xmm2 = alpha)
    vmulsd  %xmm3, %xmm5, %xmm5   # beta * y_i   (xmm3 = beta)
    vaddsd  %xmm4, %xmm5, %xmm5   # y_i

    # Store y[i]
    vmovsd  %xmm5, (%r9,%rdi,8)

    # Next row
    incq    %rdi
    addq    %r11, %rsi            # A_row += stride
    addq    %r11, %rdx            # B_row += stride
    cmpq    %r10, %rdi
    jl      .outer_loop

    # Clean up
    vzeroupper
    popq    %rbx
    ret

.size gesummv, .-gesummv
