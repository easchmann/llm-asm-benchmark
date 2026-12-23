.text
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    xorq    %rcx, %rcx              # index = 0
    movq    %rdi, %rax              # rax = n
    movq    %rax, %r8
    andq    $-4, %r8                # r8 = n rounded down to multiple of 4

.vec_loop:
    cmpq    %r8, %rcx
    je      .vec_done
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .vec_loop

.vec_done:
    # horizontal reduce ymm0 (4 doubles) -> xmm0 (1 double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.rem_loop:
    cmpq    %rax, %rcx
    je      .done
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .rem_loop

.done:
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
