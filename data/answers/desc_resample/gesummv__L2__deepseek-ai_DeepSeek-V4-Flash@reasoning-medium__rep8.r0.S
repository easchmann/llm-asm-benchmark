    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to callee-saved registers
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = A (row-major)
    mov     %rdx, %r14          # r14 = B
    mov     %rcx, %r15          # r15 = tmp
    mov     %r8, %rbx           # rbx = x
    mov     %r9, %rbp           # rbp = y

    # Save alpha and beta
    vmovsd  %xmm0, %xmm8        # xmm8 = alpha
    vmovsd  %xmm1, %xmm9        # xmm9 = beta

    # Precompute vector count = n/4 and remainder = n%4
    mov     %r12, %r9
    shr     $2, %r9             # r9 = n/4
    mov     %r12, %r8
    and     $3, %r8             # r8 = n%4

    # Row stride in bytes = n * 8
    mov     %r12, %r11
    shl     $3, %r11            # r11 = n*8

    # ============ First pass: tmp = A * x ============
    xor     %r10, %r10          # i = 0
.L1_row_loop:
    # Start of current A row
    mov     %r13, %rsi          # rsi = A row pointer
    mov     %rbx, %rdi          # rdi = x pointer

    # Initialize accumulators
    vxorpd  %ymm4, %ymm4, %ymm4 # vector accumulator
    vxorpd  %xmm2, %xmm2, %xmm2 # scalar accumulator

    # Vector loop (4 doubles at a time)
    mov     %r9, %rcx           # rcx = vector_count
    test    %rcx, %rcx
    jz      .L1_vec_done
.L1_vec_loop:
    vmovupd (%rsi), %ymm5       # load 4 A elements
    vmovupd (%rdi), %ymm6       # load 4 x elements
    vmulpd  %ymm5, %ymm6, %ymm5 # A * x
    vaddpd  %ymm5, %ymm4, %ymm4 # accumulate
    add     $32, %rsi
    add     $32, %rdi
    dec     %rcx
    jnz     .L1_vec_loop
.L1_vec_done:

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4 # low lane = sum
    vaddsd  %xmm4, %xmm2, %xmm2

    # Scalar remainder loop
    mov     %r8, %rcx
    test    %rcx, %rcx
    jz      .L1_rem_done
.L1_rem_loop:
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .L1_rem_loop
.L1_rem_done:

    # tmp[i] = sum
    vmovsd  %xmm2, (%r15)

    # Advance A row pointer and tmp pointer
    add     %r11, %r13          # next A row
    add     $8, %r15            # next tmp element
    inc     %r10
    cmp     %r12, %r10
    jl      .L1_row_loop

    # Reset tmp pointer to start for second pass
    mov     %r15, %r13
    sub     %r11, %r13          # r13 = tmp start (original tmp)

    # ============ Second pass: y = alpha*tmp + beta*(B*x) ============
    xor     %r10, %r10          # i = 0
.L2_row_loop:
    # Start of current B row
    mov     %r14, %rsi          # rsi = B row pointer
    mov     %rbx, %rdi          # rdi = x pointer

    # Initialize accumulators
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm2, %xmm2, %xmm2

    # Vector loop
    mov     %r9, %rcx
    test    %rcx, %rcx
    jz      .L2_vec_done
.L2_vec_loop:
    vmovupd (%rsi), %ymm5
    vmovupd (%rdi), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    add     $32, %rsi
    add     $32, %rdi
    dec     %rcx
    jnz     .L2_vec_loop
.L2_vec_done:

    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Scalar remainder loop
    mov     %r8, %rcx
    test    %rcx, %rcx
    jz      .L2_rem_done
.L2_rem_loop:
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .L2_rem_loop
.L2_rem_done:

    # xmm2 = dot product B_i * x
    vmovsd  (%r13), %xmm3       # tmp[i]
    vmulsd  %xmm8, %xmm3, %xmm0 # alpha * tmp
    vmulsd  %xmm9, %xmm2, %xmm1 # beta * dotB
    vaddsd  %xmm1, %xmm0, %xmm0 # + beta * dotB
    vmovsd  %xmm0, (%rbp)       # y[i] = result

    # Advance pointers
    add     %r11, %r14          # next B row
    add     $8, %r13            # next tmp element
    add     $8, %rbp            # next y element
    inc     %r10
    cmp     %r12, %r10
    jl      .L2_row_loop

    # Restore callee-saved registers and return
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gesummv, .-gesummv
