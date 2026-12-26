        .text
        .globl nrm2
        .type nrm2,@function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# returns sqrt(sum(x[i]^2)) in xmm0

nrm2:
        vxorpd  %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)
        mov     %rdi, %rax            # rax = remaining count
        xor     %rcx, %rcx            # rcx = index

.Lvec_loop:
        cmp     $4, %rax
        jl      .Lreduce

        vmovupd (%rsi,%rcx,8), %ymm1
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        add     $4, %rcx
        sub     $4, %rax
        jmp     .Lvec_loop

.Lreduce:
        # reduce ymm0 (4 doubles) down to xmm0 (scalar sum)
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vzeroupper

.Lscalar_loop:
        test    %rax, %rax
        jz      .Ldone

        movsd   (%rsi,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0

        inc     %rcx
        dec     %rax
        jmp     .Lscalar_loop

.Ldone:
        sqrtsd  %xmm0, %xmm0
        ret

        .size nrm2,.-nrm2
