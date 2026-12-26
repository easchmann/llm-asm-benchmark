.text
.globl nrm2
.type nrm2,@function
nrm2:
    # rdi = n, rsi = x
    mov %rdi, %rcx          # rcx = n (remaining count)
    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = 0 (accumulator for 4 doubles)
    vxorpd %xmm2, %xmm2, %xmm2  # xmm2 = 0 (accumulator for SSE remainder)
    xor %eax, %eax          # rax = 0 (index)

    # Process blocks of 4 doubles using AVX
    cmp $4, %rcx
    jl .L_rest
.L_loop4:
    vmovupd (%rsi,%rax,8), %ymm0   # load 4 doubles
    vmulpd %ymm0, %ymm0, %ymm0     # square each
    vaddpd %ymm0, %ymm1, %ymm1     # accumulate
    add $4, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jge .L_loop4

.L_rest:
    # Handle remainders: 2 or 1 elements
    cmp $2, %rcx
    jl .L_one
    vmovupd (%rsi,%rax,8), %xmm0   # load 2 doubles
    vmulpd %xmm0, %xmm0, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2
    add $2, %rax
    sub $2, %rcx

.L_one:
    cmp $1, %rcx
    jl .L_done
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2

.L_done:
    # Reduce the 4 accumulated doubles in ymm1 to a single double
    vextractf128 $1, %ymm1, %xmm3   # high 128 bits
    vaddpd %xmm3, %xmm1, %xmm1      # low+high (two doubles)
    vpermilpd $1, %xmm1, %xmm3      # swap the two doubles
    vaddpd %xmm3, %xmm1, %xmm1      # sum them -> xmm1[0] = sum4

    # Reduce the SSE accumulator (xmm2) to a single double
    vpermilpd $1, %xmm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2[0] = sum_remaining

    # Add both parts
    vaddsd %xmm2, %xmm1, %xmm0      # xmm0[0] = total sum
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt
    ret
.size nrm2,.-nrm2
