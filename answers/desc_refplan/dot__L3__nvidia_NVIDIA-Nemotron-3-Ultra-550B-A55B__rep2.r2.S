.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %rax                # rax = n
    andq    $-4, %rax                 # rax = n & -4 (multiple of 4 for vector loop)
    vxorps  %ymm0, %ymm0, %ymm0       # clear vector accumulator (4 lanes)
    xorq    %rcx, %rcx                # rcx = element index i = 0

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lvector_end

    vmovupd (%rsi, %rcx, 8), %ymm1    # load 4 doubles from x
    vmovupd (%rdx, %rcx, 8), %ymm2    # load 4 doubles from y
    vmulpd  %ymm1, %ymm2, %ymm1       # multiply x*y -> ymm1
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rcx                  # i += 4
    jmp     .Lvector_loop

.Lvector_end:
    # Reduce ymm0 (4 partial sums) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits (lanes 2,3) -> xmm1
    addpd   %xmm1, %xmm0              # xmm0 = [sum0+sum2, sum1+sum3]
    haddpd  %xmm0, %xmm0              # xmm0[0] = total sum

    # Scalar cleanup for remaining n % 4 elements
    movq    %rdi, %rax                # rax = n
.Lscalar_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_end

    movsd   (%rsi, %rcx, 8), %xmm1    # load x[i]
    mulsd   (%rdx, %rcx, 8), %xmm1    # multiply by y[i]
    addsd   %xmm1, %xmm0              # accumulate
    incq    %rcx                      # i += 1
    jmp     .Lscalar_loop

.Lscalar_end:
    vzeroupper                        # avoid SSE/AVX transition penalty
    ret

.size dot, .-dot
