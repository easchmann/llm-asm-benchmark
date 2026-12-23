.section .text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4 (largest multiple of 4 <= n)
    vxorpd  %ymm0, %ymm0, %ymm0   # clear vector accumulator (4 lanes)
    xorq    %rcx, %rcx            # rcx = element index i = 0

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce              # if i >= n& -4, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1        # load x[i..i+3] (unaligned)
    vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1 # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0           # accumulator += ymm1

    addq    $4, %rcx              # i += 4
    jmp     .Lvector_loop

.Lreduce:
    # Horizontal sum of the 4 lanes in ymm0 -> low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1         # xmm1 = upper 128 bits of ymm0
    vaddpd       %xmm1, %xmm0, %xmm0      # xmm0 = lower + upper (2 partial sums)
    vhaddpd      %xmm0, %xmm0, %xmm0      # xmm0 = [sum0+sum1, sum0+sum1]
    vhaddpd      %xmm0, %xmm0, %xmm0      # xmm0 = [total, total]

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone                # if i >= n, finish

    vmovsd  (%rsi, %rcx, 8), %xmm1        # load x[i]
    vmulsd  (%rdx, %rcx, 8), %xmm1, %xmm1 # xmm1 *= y[i]
    vaddsd  %xmm1, %xmm0, %xmm0           # scalar accumulate into low lane

    incq    %rcx                # i += 1
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper                  # avoid AVX/SSE transition penalty
    ret                         # result in xmm0

.size dot, .-dot
