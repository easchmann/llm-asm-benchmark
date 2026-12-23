.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Returns double in xmm0

    mov     rax, rdi            # rax = n
    and     rax, -4             # rax = n & -4 (largest multiple of 4 <= n)
    xor     rcx, rcx            # rcx = i = 0
    vxorpd  ymm0, ymm0, ymm0    # vector accumulator = 0

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lvector_done       # if i >= n_aligned, exit vector loop

    vmovupd ymm1, [rsi + rcx*8] # load 4 doubles (unaligned)
    vmulpd  ymm1, ymm1, ymm1    # square each element
    vaddpd  ymm0, ymm0, ymm1    # accumulate
    add     rcx, 4              # i += 4
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce ymm0 (4 lanes) to xmm0[0]
    vextractf128 xmm1, ymm0, 1  # xmm1 = high 128 bits of ymm0
    vaddpd  xmm0, xmm0, xmm1    # xmm0 = low + high (2 lanes)
    vhaddpd xmm0, xmm0, xmm0    # horizontal add: xmm0[0] = sum of 2 lanes, xmm0[1] = same
    # xmm0[0] now holds the sum of all 4 vector lanes

.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Lscalar_done       # if i >= n, exit scalar loop

    vmovsd  xmm1, [rsi + rcx*8] # load double
    vmulsd  xmm1, xmm1, xmm1    # square
    vaddsd  xmm0, xmm0, xmm1    # accumulate scalar
    inc     rcx                 # i += 1
    jmp     .Lscalar_loop

.Lscalar_done:
    vsqrtsd xmm0, xmm0, xmm0    # sqrt of low lane
    vzeroupper                  # clean upper YMM state for ABI
    ret

.size nrm2, .-nrm2
