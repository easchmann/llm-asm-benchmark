# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]*x[i]) for i in [0, n)

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # xmm0 = vector accumulator (4 doubles), xmm1 = scalar tail accumulator
    vpxor   xmm0, xmm0, xmm0
    vpxor   xmm1, xmm1, xmm1

    # main loop: process 4 doubles at a time with AVX
.Lmain_loop:
    cmp     rdi, 4
    jl      .Ltail
    vmovupd ymm2, [rsi]                 # load 4 doubles (unaligned ok)
    vmulpd  ymm2, ymm2, ymm2            # square them
    vaddpd  ymm0, ymm0, ymm2            # accumulate
    add     rsi, 32
    sub     rdi, 4
    jmp     .Lmain_loop

    # tail loop: handle remaining elements one at a time
.Ltail:
    test    rdi, rdi
    jle     .Lreduce
.Ltail_loop:
    vmovsd  xmm2, [rsi]
    vmulsd  xmm2, xmm2, xmm2
    vaddsd  xmm1, xmm1, xmm2
    add     rsi, 8
    dec     rdi
    jnz     .Ltail_loop

    # horizontal reduction of the 4-lane vector accumulator
.Lreduce:
    vextractf128 xmm2, ymm0, 1          # high 128 bits of ymm0
    vaddpd  xmm2, xmm2, xmm0            # add low 128 bits
    vhaddpd xmm2, xmm2, xmm2            # {a0+a1, a2+a3, a0+a1, a2+a3}
    vhaddpd xmm2, xmm2, xmm2            # {sum, sum, sum, sum}
    vaddsd  xmm1, xmm1, xmm2            # add vector sum to tail sum
    vsqrtsd xmm0, xmm0, xmm1            # sqrt(result)
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
