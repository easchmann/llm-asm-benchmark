.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbx                # save callee-saved register
    pushq   %rdx                # save B pointer (caller-saved, but we need it later)

    # Register assignment after prologue:
    # r11 = n
    # r10 = row stride (n*8)
    # rsi = current row of A (later tmp pointer)
    # rdx = B (restored after A*x)
    # rcx = tmp (later free for counter)
    # r8  = x
    # r9  = y
    # rax, rdi = moving pointers in inner loops
    # rbx = outer loop index
    # xmm0 = alpha, xmm1 = beta (from caller)
    # ymm2 = broadcast alpha, ymm3 = broadcast beta
    # xmm5 = scalar alpha, xmm4 = scalar beta

    movq    %rdi, %r11          # r11 = n
    leaq    (%r11,%r11,8), %r10 # r10 = n*8 (row stride in bytes)  [actually n*8 = n<<3]
    shlq    $3, %r10            # r10 = n * 8

    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta (broadcast)
    vmovsd  %xmm0, %xmm5        # xmm5 = scalar alpha
    vmovsd  %xmm1, %xmm4        # xmm4 = scalar beta

    # ------------------------------------------------------------
    # Compute tmp = A * x
    # ------------------------------------------------------------
    xorq    %rbx, %rbx          # i = 0
.Louter_A:
    movq    %rsi, %rax          # rax = start of current row of A
    movq    %r8, %rdi           # rdi = pointer to x
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    # Vectorized loop (4 doubles per iteration)
    movq    %r11, %rdx
    shrq    $2, %rdx            # rdx = n/4
.Linner_A_vec:
    vmovupd (%rax), %ymm1       # load 4 elements from A
    vmovupd (%rdi), %ymm4       # load 4 elements from x
    vfmadd231pd %ymm1, %ymm4, %ymm0  # acc += A * x
    addq    $32, %rax
    addq    $32, %rdi
    decq    %rdx
    jne     .Linner_A_vec

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Remainder loop (n % 4 elements)
    movq    %r11, %rdx
    andq    $3, %rdx            # rdx = n % 4
.Linner_A_scalar:
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdi), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rdx
    jne     .Linner_A_scalar

    # Store result to tmp[i]
    vmovsd  %xmm0, (%rcx,%rbx,8)

    # Next row
    addq    %r10, %rsi          # advance A row pointer
    incq    %rbx
    cmpq    %r11, %rbx
    jne     .Louter_A

    # ------------------------------------------------------------
    # Compute y = alpha * tmp + beta * B * x
    # ------------------------------------------------------------
    popq    %rdx                # restore B pointer into rdx
    movq    %rcx, %rsi          # rsi = tmp (free rcx for counter)

    xorq    %rbx, %rbx          # i = 0
.Louter_B:
    movq    %rdx, %rax          # rax = start of current row of B
    movq    %r8, %rdi           # rdi = pointer to x
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    # Vectorized loop
    movq    %r11, %rcx
    shrq    $2, %rcx            # rcx = n/4
.Linner_B_vec:
    vmovupd (%rax), %ymm1
    vmovupd (%rdi), %ymm4
    vfmadd231pd %ymm1, %ymm4, %ymm0
    addq    $32, %rax
    addq    $32, %rdi
    decq    %rcx
    jne     .Linner_B_vec

    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Remainder loop
    movq    %r11, %rcx
    andq    $3, %rcx
.Linner_B_scalar:
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdi), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rcx
    jne     .Linner_B_scalar

    # xmm0 now holds (B*x)_i
    vmulsd  %xmm4, %xmm0, %xmm0     # multiply by beta
    vmovsd  (%rsi,%rbx,8), %xmm1    # load tmp[i]
    vmulsd  %xmm5, %xmm1, %xmm1     # multiply by alpha
    vaddsd  %xmm1, %xmm0, %xmm0     # alpha*tmp + beta*Bx
    vmovsd  %xmm0, (%r9,%rbx,8)     # store to y[i]

    # Next row
    addq    %r10, %rdx          # advance B row pointer
    incq    %rbx
    cmpq    %r11, %rbx
    jne     .Louter_B

    popq    %rbx
    ret
.size gesummv, .-gesummv
