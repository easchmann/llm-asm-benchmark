    .text
    .globl scal
    .type scal, @function
scal:
    # Save scalar a in xmm3 (we need it later for scalar tail)
    movsd %xmm0, %xmm3

    # Broadcast a to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1   # ymm1 = {a, a, a, a}

    # Compute number of full 4‑element vectors and remainder
    movq %rdi, %rax             # rax = n
    andq $3, %rax               # rax = n % 4
    shrq $2, %rdi               # rdi = n / 4

    # Vector loop (4 doubles per iteration)
    test %rdi, %rdi
    jz  .Lrem
.Lloop:
    vmovupd (%rsi), %ymm0       # load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm0  # multiply by a
    vmovupd %ymm0, (%rsi)       # store back
    addq $32, %rsi              # advance pointer by 4 doubles
    decq %rdi
    jnz .Lloop

    # Scalar tail (0..3 remaining elements)
.Lrem:
    test %rax, %rax
    jz  .Ldone
.Lremloop:
    movsd (%rsi), %xmm0         # load double
    mulsd %xmm3, %xmm0          # multiply by a
    movsd %xmm0, (%rsi)         # store back
    addq $8, %rsi               # advance pointer by 1 double
    decq %rax
    jnz .Lremloop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
