.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    mov     %rdi, %rax          # rax = n
    test    %rax, %rax
    jz      .Lzero              # handle n == 0 (though spec says n >= 1)

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    mov     %rax, %rcx
    shr     $2, %rcx            # rcx = n / 4
    jz      .Lremainder         # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1       # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1 # square each element
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    add     $32, %rsi           # advance pointer by 4*8 = 32 bytes
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    and     $3, %rax            # rax = n % 4
    jz      .Lhsum

.Lscalar_loop:
    movsd   (%rsi), %xmm1       # load one double
    mulsd   %xmm1, %xmm1        # square
    addsd   %xmm1, %xmm0        # add to low lane of ymm0
    add     $8, %rsi
    dec     %rax
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of ymm0 (4 partial sums) into xmm0 low
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low -> [lane0+lane2, lane1+lane3]
    vmovhlps %xmm0, %xmm0, %xmm1    # xmm1[63:0] = xmm0[127:64] (lane1+lane3)
    vaddsd  %xmm1, %xmm0, %xmm0     # sum the two doubles -> total sum in xmm0[63:0]

    vsqrtsd %xmm0, %xmm0, %xmm0     # square root
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
