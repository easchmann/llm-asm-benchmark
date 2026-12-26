.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (length)
    # rsi = x (pointer to double array)
    # Return value in xmm0

    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4 (largest multiple of 4 <= n)
    xor     %rcx, %rcx            # rcx = element index i = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = vector accumulator (4 doubles) = 0

.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lvec_done            # if i >= n_multiple_4, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1    # load 4 doubles from x[i] (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1       # square each element
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate squares
    add     $4, %rcx                  # i += 4
    jmp     .Lvec_loop

.Lvec_done:
    # Horizontal reduction of ymm0 (4 lanes) into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits of ymm0 (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = low 128 bits + high 128 bits (lanes 0+2, 1+3)
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = (lane0+lane2) + (lane1+lane3), total sum in low lane

    # Scalar tail loop for remaining elements (n % 4)
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Lscalar_done             # if i >= n, exit scalar loop

    movsd   (%rsi, %rcx, 8), %xmm1    # load x[i]
    mulsd   %xmm1, %xmm1              # square
    addsd   %xmm1, %xmm0              # accumulate into low lane of xmm0
    inc     %rcx                      # i += 1
    jmp     .Lscalar_loop

.Lscalar_done:
    sqrtsd  %xmm0, %xmm0              # sqrt of sum
    vzeroupper                        # clean upper YMM state for SSE callers
    ret

.size nrm2, .-nrm2
