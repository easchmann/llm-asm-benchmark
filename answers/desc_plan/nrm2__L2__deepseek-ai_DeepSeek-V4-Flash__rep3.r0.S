    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Input: %rdi = n, %rsi = x
    # Output: %xmm0 = Euclidean norm

    # Initialize vector accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0    # 8-lane accumulator for main loop

    # Compute main loop count: n / 8
    movq %rdi, %rax
    shrq $3, %rax                 # rax = n/8 (floor)

    # Compute remainder count: n & 7
    movq %rdi, %rcx
    andq $7, %rcx                 # rcx = n % 8

    # Main vectorized loop (process 8 doubles at a time)
    xorl %edx, %edx               # loop index = 0
.Lmain_loop:
    cmpq %rax, %rdx
    jge .Lmain_done

    # Load 8 doubles from x + 8*idx*8 = x + 64*idx
    leaq (%rsi, %rdx, 8), %r8     # r8 = x + idx*8 (but need *8 for doubles, so *64 total)
    shlq $3, %r8                  # r8 = x + idx*64
    vmovupd (%r8), %ymm2          # ymm2 = x[8*idx..8*idx+7]
    vmulpd %ymm2, %ymm2, %ymm2    # square
    vaddpd %ymm2, %ymm0, %ymm0    # accumulate

    incq %rdx
    jmp .Lmain_loop

.Lmain_done:
    # Reduce ymm0 (8 lanes) to xmm0 (4 lanes) and then to scalar
    vextractf128 $1, %ymm0, %xmm2 # xmm2 = upper 4 doubles
    vaddpd %xmm0, %xmm2, %xmm0    # xmm0 = lower 4 + upper 4

    # Horizontal add twice to get sum in low double of xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar accumulator for remainder (initially zero)
    vxorpd %xmm1, %xmm1, %xmm1

    # Handle remainder elements (if any)
    testq %rcx, %rcx
    jz .Lno_remainder

    # Compute start index for remainder: n - remainder = n - (n&7) = n - remainder
    subq %rcx, %rdi               # rdi = n - remainder (start index)
    xorl %edx, %edx               # loop index = 0

.Lrem_loop:
    cmpq %rcx, %rdx
    jge .Lrem_done

    # Load double at x + (start_idx + idx)*8
    leaq (%rsi, %rdi, 8), %r8     # r8 = x + start_idx*8
    movsd (%r8, %rdx, 8), %xmm3   # load one double
    mulsd %xmm3, %xmm3            # square
    addsd %xmm3, %xmm1            # accumulate scalar

    incq %rdx
    incq %rdi                     # advance start index
    jmp .Lrem_loop

.Lrem_done:
    # Add scalar remainder sum to main sum
    addsd %xmm1, %xmm0

.Lno_remainder:
    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Return (result is in xmm0)
    ret

    .size nrm2, .-nrm2
