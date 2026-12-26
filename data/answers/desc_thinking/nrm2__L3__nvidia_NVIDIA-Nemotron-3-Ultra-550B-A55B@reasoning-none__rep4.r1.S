.global nrm2
.type nrm2, @function

.section .text
nrm2:
    # rdi = n, rsi = x
    testq   %rdi, %rdi
    jle     .Lzero_return

    # Initialize accumulators
    xorpd   %xmm1, %xmm1        # vector sum (high)
    xorpd   %xmm2, %xmm2        # scalar sum (low)
    xorpd   %xmm3, %xmm3        # zero constant

    cmpq    $3, %rdi
    jl      .Ltail_loop

    # Align to 32-byte boundary
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .Laligned_start

    negq    %rax
    shrq    $3, %rax            # bytes -> elements
    addq    $4, %rax
    cmpq    %rdi, %rax
    cmova   %rdi, %rax
    testq   %rax, %rax
    jz      .Lvector_loop_entry

.Lalign_loop:
    movsd   (%rsi), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm2
    addq    $8, %rsi
    decq    %rax
    jnz     .Lalign_loop

    subq    %rax, %rdi
    testq   %rdi, %rdi
    jle     .Lhorizontal_add

.Laligned_start:
.Lvector_loop_entry:
    # Main vector loop: process 4 elements per iteration (256-bit)
    movq    %rdi, %rax
    shrq    $2, %rax            # n / 4
    testq   %rax, %rax
    jz      .Ltail_vector

.Lvector_loop:
    vmovupd (%rsi), %ymm0       # load 4 doubles
    vmulpd  %ymm0, %ymm0, %ymm0 # square
    vaddpd  %ymm0, %ymm1, %ymm1 # accumulate high
    addq    $32, %rsi
    decq    %rax
    jnz     .Lvector_loop

    # Horizontal add of ymm1 (4 elements) -> xmm1 (2 elements)
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm1

.Ltail_vector:
    andq    $3, %rdi            # remainder 0-3
    jz      .Lhorizontal_add

.Ltail_loop:
    movsd   (%rsi), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm2
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Lhorizontal_add:
    # Add low scalar sum (xmm2) to vector sum (xmm1[0])
    addsd   %xmm2, %xmm1
    # Add xmm1[1] to xmm1[0]
    movhlps %xmm1, %xmm0
    addsd   %xmm0, %xmm1
    # sqrt
    sqrtsd  %xmm1, %xmm0
    ret

.Lzero_return:
    xorpd   %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
