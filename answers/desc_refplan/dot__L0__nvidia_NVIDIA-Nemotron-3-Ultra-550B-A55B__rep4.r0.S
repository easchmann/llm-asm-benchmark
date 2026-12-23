.text
.globl dot
.type dot, @function
dot:
        vxorpd   %ymm0, %ymm0, %ymm0        # clear vector accumulator (4 lanes)
        xorq     %rcx, %rcx                 # i = 0
        movq     %rdi, %rax                 # rax = n
        andq     $-4, %rax                  # rax = n & -4  (element count for vector loop)

.Lvector_loop:
        cmpq     %rax, %rcx
        jge      .Lreduce                   # if i >= vector_limit, exit vector loop

        vmovupd  (%rsi, %rcx, 8), %ymm1     # load x[i..i+3] (unaligned)
        vmulpd   (%rdx, %rcx, 8), %ymm1, %ymm1  # ymm1 *= y[i..i+3]
        vaddpd   %ymm1, %ymm0, %ymm0        # accumulator += ymm1
        addq     $4, %rcx                   # i += 4
        jmp      .Lvector_loop

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1       # xmm1 = upper 128 bits of accumulator
        vaddpd   %xmm1, %xmm0, %xmm0        # add upper to lower (2 partial sums)
        vhaddpd  %xmm0, %xmm0, %xmm0        # horizontal add -> total sum in low 64 bits of xmm0

        cmpq     %rdi, %rcx                 # compare i with original n
        jge      .Ldone                     # if no remainder, finish

.Lscalar_loop:
        vmovsd   (%rsi, %rcx, 8), %xmm1     # load x[i]
        vmulsd   (%rdx, %rcx, 8), %xmm1, %xmm1  # xmm1 *= y[i]
        vaddsd   %xmm1, %xmm0, %xmm0        # scalar accumulate
        incq     %rcx
        cmpq     %rdi, %rcx
        jl       .Lscalar_loop

.Ldone:
        vzeroupper                          # clear upper YMM state, keep xmm0
        ret

.size dot, .-dot
