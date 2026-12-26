.globl nrm2
.type nrm2, @function
nrm2:
    pushq %rbp
    movq %rsp, %rbp

    # %rdi = n, %rsi = x
    movq %rdi, %rcx          # rcx = remaining element count
    movq %rsi, %r8           # r8 = current pointer

    # Four YMM accumulators for ILP
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    testq %rcx, %rcx
    jle .Lhorizontal_sum

    # --- Align pointer to 32-byte boundary ---
    movq %r8, %rax
    andq $31, %rax
    je .Lvector_loop

    # Misaligned: process 1-3 elements scalarly
    movq $32, %r9
    subq %rax, %r9           # bytes to boundary
    shrq $3, %r9             # elements to process (1-3)
    cmpq %rcx, %r9
    cmovaq %rcx, %r9         # r9 = count to process
    testq %r9, %r9
    jz .Lvector_loop

    movq %r9, %r10           # r10 = loop counter
.Lalign_loop:
    vmovsd (%r8), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    addq $8, %r8
    decq %r10
    jnz .Lalign_loop
    subq %r9, %rcx           # update remaining count

.Lvector_loop:
    cmpq $16, %rcx
    jl .Ltail_loop

    # Process 16 elements per iteration (4 YMM loads)
    vmovupd (%r8), %ymm4
    vmovupd 32(%r8), %ymm5
    vmovupd 64(%r8), %ymm6
    vmovupd 96(%r8), %ymm7

    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7

    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3

    addq $128, %r8           # 16 * 8 bytes
    subq $16, %rcx
    jmp .Lvector_loop

.Ltail_loop:
    testq %rcx, %rcx
    jz .Lhorizontal_sum

    # Process 4 elements (one YMM)
    cmpq $4, %rcx
    jl .Lscalar_tail

    vmovupd (%r8), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $32, %r8
    subq $4, %rcx

.Lscalar_tail:
    testq %rcx, %rcx
    jz .Lhorizontal_sum

.Lscalar_loop:
    vmovsd (%r8), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    addq $8, %r8
    decq %rcx
    jnz .Lscalar_loop

.Lhorizontal_sum:
    # Sum the four YMM accumulators (ymm0..ymm3) into ymm0
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Horizontal sum within ymm0
    # ymm0 = [a,b,c,d, e,f,g,h]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [e,f,g,h]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a+e, b+f, c+g, d+h]

    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1  # ymm1 = [e,f,g,h, a+e,b+f,c+g,d+h] (not quite)
    # Better: use vpermpd or shuffle
    # Standard horizontal sum for 4 doubles in xmm0:
    vmovhlps %xmm0, %xmm1, %xmm1   # xmm1 = [c+g, d+h, ?, ?] (high 64 of each lane? No, xmm only)
    # vmovhlps moves high 64 of xmm0 to low 64 of xmm1, high 64 of xmm1 to high 64 of xmm1? No.
    # vmovhlps xmm0, xmm1, xmm1 -> xmm1[63:0] = xmm0[127:64], xmm1[127:64] = xmm1[127:64]
    # Simpler:
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 = [a+e+b+f, c+g+d+h, ...]
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[63:0] = sum of all 4

    # Extract scalar and sqrt
    vmovsd %xmm0, %xmm0            # ensure low 64 has sum
    vsqrtsd %xmm0, %xmm0

    # Epilogue
    popq %rbp
    ret
.size nrm2, .-nrm2
