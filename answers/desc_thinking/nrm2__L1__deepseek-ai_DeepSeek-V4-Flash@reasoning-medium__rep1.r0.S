.text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (long), rsi = x (const double*)
    xor %edx, %edx                 # i = 0
    vxorpd %ymm0, %ymm0, %ymm0     # sum = 0

    cmp $4, %rdi
    jl .L_tail                     # n < 4, scalar only

    # Vector loop: process 4 doubles at a time
    mov %rdi, %rcx
    andq $-4, %rcx                 # rcx = n & ~3 (largest multiple of 4 <= n)

.L_loop:
    vmovupd (%rsi,%rdx,8), %ymm1   # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1     # square each
    vaddpd %ymm1, %ymm0, %ymm0     # accumulate
    addq $4, %rdx
    cmpq %rcx, %rdx
    jl .L_loop

    # Reduce 4 lanes to a single scalar in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # sum low+high
    vpermilpd $1, %xmm0, %xmm1     # swap doubles
    vaddpd %xmm1, %xmm0, %xmm0     # both lanes = total sum

.L_tail:
    cmpq %rdi, %rdx
    jge .L_end                     # no remaining elements

.L_tail_loop:
    movsd (%rsi,%rdx,8), %xmm1     # load one double
    mulsd %xmm1, %xmm1             # square
    addsd %xmm1, %xmm0             # accumulate
    incq %rdx
    cmpq %rdi, %rdx
    jl .L_tail_loop

.L_end:
    sqrtsd %xmm0, %xmm0            # sqrt(final sum)
    vzeroupper
    ret

.size nrm2, .-nrm2
