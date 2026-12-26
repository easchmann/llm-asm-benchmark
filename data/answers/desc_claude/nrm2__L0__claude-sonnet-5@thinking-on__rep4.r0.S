.text
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# returns sqrt(sum(x[i]^2)) in xmm0

nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    xor     %rax, %rax            # index i = 0

    mov     %rdi, %r9
    and     $-4, %r9              # r9 = n rounded down to multiple of 4

.Lvec_loop:
    cmp     %r9, %rax
    jge     .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal reduce ymm0 -> xmm0 (scalar sum)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vzeroupper

.Lscalar_loop:
    cmp     %rdi, %rax
    jge     .Lfinish
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Lscalar_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
