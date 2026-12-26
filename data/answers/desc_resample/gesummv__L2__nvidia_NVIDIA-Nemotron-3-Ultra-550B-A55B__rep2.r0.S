.globl gesummv
.type gesummv, @function
gesummv:
    # Save alpha and beta on stack (16 bytes)
    sub     $48, %rsp
    vmovsd  %xmm0, (%rsp)          # alpha
    vmovsd  %xmm1, 8(%rsp)         # beta

    # Load x and y pointers (7th and 8th arguments)
    mov     56(%rsp), %r10         # x
    mov     64(%rsp), %r11         # y

    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register assignment:
    # %r12 = n
    # %r13 = A (base)
    # %r14 = B (base)
    # %r15 = tmp (base)
    # %r10 = x (base)
    # %r11 = y (base)
    mov     %rdi, %r12
    mov     %rcx, %r13
    mov     %r8,  %r14
    mov     %r9,  %r15

    # -----------------------------------------------------------------
    # tmp = A * x
    # -----------------------------------------------------------------
    xor     %rax, %rax             # row index i = 0
    mov     %r13, %rbx             # current row pointer for A
.Lrow_A:
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator
    xor     %rdx, %rdx             # column index j = 0

    # Vectorized part: process 4 doubles per iteration
    mov     %r12, %rcx
    and     $-4, %rcx              # rcx = n & ~3
    jz      .Lscalar_A

.Lvec_loop_A:
    vmovupd (%rbx,%rdx,8), %ymm1   # load 4 elements from A row
    vmovupd (%r10,%rdx,8), %ymm2   # load 4 elements from x
    vmulpd  %ymm2, %ymm1, %ymm1    # multiply
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $4, %rdx
    cmp     %rcx, %rdx
    jl      .Lvec_loop_A

.Lscalar_A:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Remainder elements (n % 4)
    cmp     %r12, %rdx
    jge     .Lstore_tmp_A
.Lrem_loop_A:
    vmovsd  (%rbx,%rdx,8), %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lrem_loop_A

.Lstore_tmp_A:
    vmovsd  %xmm0, (%r15,%rax,8)   # tmp[i] = dot product

    # Next row
    inc     %rax
    lea     (%rbx,%r12,8), %rbx    # advance row pointer by n*8 bytes
    cmp     %r12, %rax
    jl      .Lrow_A

    # -----------------------------------------------------------------
    # y = beta * B * x
    # -----------------------------------------------------------------
    vmovsd  56(%rsp), %xmm3        # reload beta
    xor     %rax, %rax
    mov     %r14, %rbx             # current row pointer for B
.Lrow_B:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rdx, %rdx

    mov     %r12, %rcx
    and     $-4, %rcx
    jz      .Lscalar_B

.Lvec_loop_B:
    vmovupd (%rbx,%rdx,8), %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rdx
    cmp     %rcx, %rdx
    jl      .Lvec_loop_B

.Lscalar_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    cmp     %r12, %rdx
    jge     .Lscale_store_B
.Lrem_loop_B:
    vmovsd  (%rbx,%rdx,8), %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lrem_loop_B

.Lscale_store_B:
    vmulsd  %xmm3, %xmm0, %xmm0    # multiply by beta
    vmovsd  %xmm0, (%r11,%rax,8)   # y[i] = beta * (B*x)[i]

    inc     %rax
    lea     (%rbx,%r12,8), %rbx
    cmp     %r12, %rax
    jl      .Lrow_B

    # -----------------------------------------------------------------
    # y += alpha * tmp
    # -----------------------------------------------------------------
    vmovsd  48(%rsp), %xmm3        # reload alpha
    xor     %rax, %rax
.Ladd_loop:
    vmovsd  (%r11,%rax,8), %xmm0   # y[i]
    vmovsd  (%r15,%rax,8), %xmm1   # tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm1    # alpha * tmp[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)   # store back to y[i]
    inc     %rax
    cmp     %r12, %rax
    jl      .Ladd_loop

    # -----------------------------------------------------------------
    # Epilogue
    # -----------------------------------------------------------------
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    add     $48, %rsp
    ret

.size gesummv, .-gesummv
