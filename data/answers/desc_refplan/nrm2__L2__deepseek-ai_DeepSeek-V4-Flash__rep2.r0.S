.file "nrm2.s"
.text
.globl nrm2
.type nrm2, @function

nrm2:
    # n in %rdi, x in %rsi
    vxorpd %ymm0, %ymm0, %ymm0    # zero accumulator
    movq %rdi, %rax
    andq $-4, %rax                # rax = n & ~3

    xorl %ecx, %ecx
.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lvector_done
    vmovupd (%rsi,%rcx,8), %ymm1  # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1    # square them
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    addq $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    # horizontal sum across ymm0
    vextractf128 $1, %ymm0, %xmm1 # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0    # add low+high
    vhaddpd %xmm0, %xmm0, %xmm0   # add the two low lanes
    # now xmm0[0] contains sum of squares

    # scalar tail
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Lsqrt
    movsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt
    vzeroupper
    ret
.size nrm2, .-nrm2
