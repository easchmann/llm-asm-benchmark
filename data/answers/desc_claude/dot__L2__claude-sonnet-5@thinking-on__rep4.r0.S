        .text
        .globl dot
        .type dot,@function
dot:
        # rdi = n, rsi = x, rdx = y
        vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator
        xor     %rcx, %rcx                # index i = 0
        mov     %rdi, %rax                 # rax = n
        cmp     $4, %rax
        jl      .Ltail

        mov     %rax, %r8
        and     $-4, %r8                   # r8 = n rounded down to multiple of 4

.Lloop:
        vmovupd (%rsi,%rcx,8), %ymm1
        vmovupd (%rdx,%rcx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        add     $4, %rcx
        cmp     %r8, %rcx
        jl      .Lloop

.Ltail:
        # Horizontal sum of ymm0 into xmm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar:
        cmp     %rax, %rcx
        jge     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmovsd  (%rdx,%rcx,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size dot, .-dot
