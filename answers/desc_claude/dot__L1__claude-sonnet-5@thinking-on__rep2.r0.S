        .text
        .globl  dot
        .type   dot, @function

dot:
        # rdi = n, rsi = x, rdx = y
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator (4 doubles) = 0
        xor     %rcx, %rcx              # index = 0

        mov     %rdi, %r8
        and     $-4, %r8                # r8 = n rounded down to multiple of 4
        test    %r8, %r8
        je      .Lremainder_start

.Lvec_loop:
        vmovupd (%rsi,%rcx,8), %ymm1
        vmovupd (%rdx,%rcx,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        add     $4, %rcx
        cmp     %r8, %rcx
        jl      .Lvec_loop

.Lremainder_start:
        # horizontal reduce ymm0 -> scalar in xmm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
        cmp     %rdi, %rcx
        jge     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmovsd  (%rdx,%rcx,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rcx
        jmp     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
