.section .text
.global nrm2
.type nrm2, @function
.align 16
nrm2:
    /* rdi = n, rsi = x */
    vxorpd   %ymm0, %ymm0, %ymm0          # clear vector accumulator
    mov      %rdi, %rax                   # rax = n
    and      $-4, %rax                    # rax = n & -4 (multiple of 4)
    xor      %rcx, %rcx                   # rcx = index i = 0
    test     %rax, %rax
    jz       2f                           # skip vector loop if n < 4

1:  /* vector loop: process 4 doubles per iteration */
    vmovupd  (%rsi,%rcx,8), %ymm1         # load x[i..i+3] (unaligned)
    vmulpd   %ymm1, %ymm1, %ymm1          # square
    vaddpd   %ymm1, %ymm0, %ymm0          # accumulate
    add      $4, %rcx
    cmp      %rax, %rcx
    jl       1b

2:  /* horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1         # upper 128 bits
    vaddpd   %xmm1, %xmm0, %xmm0          # add upper to lower
    vhaddpd  %xmm0, %xmm0, %xmm0          # hadd: xmm0[0] = sum of all 4 lanes

3:  /* scalar tail loop */
    cmp      %rdi, %rcx
    jge      4f
    vmovsd   (%rsi,%rcx,8), %xmm1         # load x[i]
    vmulsd   %xmm1, %xmm1, %xmm1          # square
    vaddsd   %xmm1, %xmm0, %xmm0          # accumulate
    inc      %rcx
    jmp      3b

4:  /* final square root and cleanup */
    vsqrtsd  %xmm0, %xmm0, %xmm0          # sqrt of low lane
    vzeroupper                            # clear upper YMM state
    ret
.size nrm2, .-nrm2
