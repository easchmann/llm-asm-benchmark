.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    mov     rax, rdi                # rax = n
    and     rax, -4                 # rax = n & -4 (multiple of 4 for vector loop)
    vxorps  ymm0, ymm0, ymm0        # clear vector accumulator (4 lanes)
    xor     rcx, rcx                # rcx = element index i = 0

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lvector_end

    vmovupd ymm1, (rsi, rcx, 8)     # load 4 doubles from x
    vmulpd  ymm1, ymm1, (rdx, rcx, 8) # multiply by y
    vaddpd  ymm0, ymm0, ymm1        # accumulate
    add     rcx, 4                  # i += 4
    jmp     .Lvector_loop

.Lvector_end:
    # Reduce ymm0 (4 partial sums) to scalar in xmm0
    vextractf128 xmm1, ymm0, 1      # high 128 bits (lanes 2,3) -> xmm1
    addpd   xmm0, xmm1              # xmm0 = [sum0+sum2, sum1+sum3]
    haddpd  xmm0, xmm0              # xmm0[0] = total sum

    # Scalar cleanup for remaining n % 4 elements
    mov     rax, rdi                # rax = n
.Lscalar_loop:
    cmp     rcx, rax
    jge     .Lscalar_end

    movsd   xmm1, (rsi, rcx, 8)     # load x[i]
    mulsd   xmm1, (rdx, rcx, 8)     # multiply by y[i]
    addsd   xmm0, xmm1              # accumulate
    inc     rcx                     # i += 1
    jmp     .Lscalar_loop

.Lscalar_end:
    vzeroupper                      # avoid SSE/AVX transition penalty
    ret

.size dot, .-dot
