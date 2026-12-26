.section .text
.globl gesummv
.type gesummv, @function
.align 16

gesummv:
    # Save callee-saved registers that we use for persistent values
    # R12 = n, R13 = A, R14 = B, R15 = x, RBX = tmp, RBP = y
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # A
    mov     %rdx, %r14          # B
    mov     %r8,  %r15          # x
    mov     %rcx, %rbx          # tmp
    mov     %r9,  %rbp          # y

    # Allocate stack space for alpha and beta (16 bytes) and keep 16-byte alignment
    sub     $32, %rsp
    vmovsd  %xmm0, (%rsp)       # store alpha
    vmovsd  %xmm1, 8(%rsp)      # store beta

    # Precompute row stride in bytes: n * 8
    mov     %r12, %r10
    shl     $3, %r10            # r10 = n * 8

    # ------------------------------------------------------------------
    # Step 1: Compute tmp = A * x
    # ------------------------------------------------------------------
    xor     %rax, %rax          # i = 0
    mov     %r13, %r11          # row_ptr = A

.L_outer_A:
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0
    xor     %rdx, %rdx          # j = 0

    # n4 = n & ~3 (largest multiple of 4 <= n)
    mov     %r12, %rcx
    and     $-4, %rcx           # rcx = n4
    test    %rcx, %rcx
    je      .L_vector_done_A

.L_vector_loop_A:
    vmovupd (%r11,%rdx,8), %ymm1       # load 4 doubles from A row
    vmovupd (%r15,%rdx,8), %ymm2       # load 4 doubles from x
    vmulpd  %ymm1, %ymm2, %ymm3        # multiply
    vaddpd  %ymm3, %ymm0, %ymm0        # accumulate
    add     $4, %rdx
    cmp     %rcx, %rdx
    jl      .L_vector_loop_A

.L_vector_done_A:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # sum in low 64 bits of xmm0

    # Scalar remainder loop
    mov     %rcx, %rdx          # j = n4
.L_scalar_loop_A:
    cmp     %r12, %rdx
    jge     .L_scalar_done_A
    vmovsd  (%r11,%rdx,8), %xmm1
    vmulsd  (%r15,%rdx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rdx
    jmp     .L_scalar_loop_A

.L_scalar_done_A:
    vmovsd  %xmm0, (%rbx,%rax,8)   # tmp[i] = sum
    inc     %rax
    add     %r10, %r11             # row_ptr += row_stride
    cmp     %r12, %rax
    jl      .L_outer_A

    # ------------------------------------------------------------------
    # Step 2: Compute y = alpha * tmp + beta * (B * x)
    # ------------------------------------------------------------------
    # Load alpha and beta as scalars and broadcast for potential vector use
    vmovsd  (%rsp), %xmm6          # alpha
    vmovsd  8(%rsp), %xmm7         # beta
    vbroadcastsd %xmm6, %ymm4      # alpha vector (not strictly needed but kept)
    vbroadcastsd %xmm7, %ymm5      # beta vector

    xor     %rax, %rax          # i = 0
    mov     %r14, %r11          # row_ptr = B

.L_outer_B:
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0
    xor     %rdx, %rdx          # j = 0

    mov     %r12, %rcx
    and     $-4, %rcx           # rcx = n4
    test    %rcx, %rcx
    je      .L_vector_done_B

.L_vector_loop_B:
    vmovupd (%r11,%rdx,8), %ymm1       # load 4 doubles from B row
    vmovupd (%r15,%rdx,8), %ymm2       # load 4 doubles from x
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %rdx
    cmp     %rcx, %rdx
    jl      .L_vector_loop_B

.L_vector_done_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    mov     %rcx, %rdx          # j = n4
.L_scalar_loop_B:
    cmp     %r12, %rdx
    jge     .L_scalar_done_B
    vmovsd  (%r11,%rdx,8), %xmm1
    vmulsd  (%r15,%rdx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rdx
    jmp     .L_scalar_loop_B

.L_scalar_done_B:
    # xmm0 = (B_i * x)
    # Load tmp[i], compute alpha*tmp[i] + beta*(B_i*x)
    vmovsd  (%rbx,%rax,8), %xmm1      # tmp[i]
    vmulsd  %xmm6, %xmm1, %xmm1       # alpha * tmp[i]
    vmulsd  %xmm7, %xmm0, %xmm0       # beta * (B_i*x)
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)      # y[i] = result

    inc     %rax
    add     %r10, %r11             # row_ptr += row_stride
    cmp     %r12, %rax
    jl      .L_outer_B

    # Restore stack and return
    add     $32, %rsp
    ret

.size gesummv, .-gesummv
