        .text
        .globl  dot
        .type   dot, @function
dot:
        # rdi = n, rsi = x, rdx = y
        # Result returned in xmm0

        vzeroall                        # clear all ymm registers
        mov     %rdi, %rax              # rax = n
        and     $-4, %rax               # rax = n & ~3 (vector count)

        xor     %ecx, %ecx              # i = 0

        # Check if vector part is needed
        test    %rax, %rax
        jz      .Lscalar_loop

.Lvector_loop:
        # Load x[i..i+3] and y[i..i+3], multiply and accumulate
        vmovupd (%rsi,%rcx,8), %ymm1   # ymm1 = x[i..i+3]
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 *= y[i..i+3]
        vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
        add     $4, %ecx                # i += 4
        cmp     %rax, %rcx
        jl      .Lvector_loop

        # Reduce ymm0 to xmm0
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper half
        vaddpd  %xmm1, %xmm0, %xmm0     # add upper to lower
        vmovhlps %xmm0, %xmm0, %xmm1    # xmm1 = high lane (element 1)
        vaddsd  %xmm1, %xmm0, %xmm0     # add to low lane (element 0)
        # xmm0 now holds the sum of the four partials in the low double

        # Move remaining scalar loop from i = rax
.Lscalar_loop:
        cmp     %rdi, %rcx              # i < n?
        jge     .Ldone
        movsd   (%rsi,%rcx,8), %xmm1    # load x[i]
        mulsd   (%rdx,%rcx,8), %xmm1    # multiply by y[i]
        addsd   %xmm1, %xmm0            # accumulate
        inc     %rcx
        jmp     .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot
