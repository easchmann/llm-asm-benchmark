    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Save inputs
    mov     rcx, rdi          # rcx = n
    mov     rdx, rsi          # rdx = x

    # Compute number of 4-element vectors and remainder
    mov     r8, rcx
    and     r8, ~3            # r8 = n / 4
    mov     r9, rcx
    and     r9, 3             # r9 = n % 4

    # Initialize vector accumulator to zero
    vpxor   ymm0, ymm0, ymm0

    # Main vector loop: process 4 doubles at a time
    test    r8, r8
    jz      .Lno_vec_loop

.Lvec_loop:
    vmovupd ymm1, [rdx]       # load 4 doubles
    vmulpd  ymm1, ymm1, ymm1  # square each
    vaddpd  ymm0, ymm0, ymm1  # accumulate
    add     rdx, 32            # advance by 4*8 bytes
    dec     r8
    jnz     .Lvec_loop

.Lno_vec_loop:
    # Reduce ymm0 (4 doubles) to a scalar
    vmovapd xmm1, ymm0        # xmm1 = [a0, a1]
    vextractf128 xmm2, ymm0, 1  # xmm2 = [a2, a3]
    vaddpd  xmm1, xmm1, xmm2  # xmm1 = [a0+a2, a1+a3]
    vmovhlps xmm2, xmm1, xmm1  # xmm2 = [a1+a3]
    vaddsd  xmm1, xmm1, xmm2  # xmm1 = (a0+a2) + (a1+a3)

    # Process remainder elements
    # r9 is 0, 1, 2, or 3
    # We'll use a simple approach: handle up to 3 elements
    # Move the scalar sum to xmm2 as accumulator
    vmovsd  xmm2, xmm1        # xmm2 = current sum

    # Handle remainder
    test    r9, r9
    jz      .Ldone_rem

.Lrem_loop:
    vmovsd  xmm3, [rdx]       # load one double
    vmulsd  xmm3, xmm3, xmm3  # square it
    vaddsd  xmm2, xmm2, xmm3  # add to accumulator
    add     rdx, 8
    dec     r9
    jnz     .Lrem_loop

.Ldone_rem:
    # Compute square root and return in xmm0
    vsqrtsd xmm0, xmm2, xmm2
    ret
    .size nrm2, .-nrm2
