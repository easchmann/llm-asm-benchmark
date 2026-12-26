.global dot
.type dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# return in xmm0

dot:
    # Vector loop processes 4 doubles per iteration (256-bit = 4*64)
    mov     rax, rdi
    and     rax, -4               # rax = n & -4  (largest multiple of 4 <= n)
    xor     rcx, rcx              # i = 0
    vxorpd  ymm0, ymm0, ymm0      # clear vector accumulator

.Lvec_loop:
    cmp     rcx, rax
    jge     .Lvec_done
    vmovupd ymm1, [rsi + rcx*8]   # load 4 doubles from x
    vmulpd  ymm1, ymm1, [rdx + rcx*8]  # multiply by 4 doubles from y
    vaddpd  ymm0, ymm0, ymm1      # accumulate
    add     rcx, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (4 partial sums) to a scalar in xmm0
    vextractf128 xmm1, ymm0, 1    # high 128 bits
    vaddpd  xmm0, xmm0, xmm1      # add high to low -> two partial sums in xmm0
    vhaddpd xmm0, xmm0, xmm0      # horizontal add -> total sum in low 64 bits of xmm0

    # Scalar loop for remaining 0..3 elements
.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Ldone
    vmovsd  xmm1, [rsi + rcx*8]
    vmulsd  xmm1, xmm1, [rdx + rcx*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
