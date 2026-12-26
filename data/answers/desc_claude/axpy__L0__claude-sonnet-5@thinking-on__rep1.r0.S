        .text
        .globl axpy
        .type axpy, @function
axpy:
        # rdi = n, xmm0 = a, rsi = x, rdx = y
        vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}

        xor     %rcx, %rcx             # rcx = index i
        mov     %rdi, %r8
        shr     $2, %r8                # r8 = n / 4 (number of 4-wide blocks)
        test    %r8, %r8
        jz      .Lrem_setup

.Lmain_loop:
        vmovupd (%rsi,%rcx,8), %ymm1   # ymm1 = x[i..i+3]
        vmovupd (%rdx,%rcx,8), %ymm2   # ymm2 = y[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm3    # ymm3 = a * x[i..i+3]
        vaddpd  %ymm3, %ymm2, %ymm2    # ymm2 = y[i..i+3] + a*x[i..i+3]
        vmovupd %ymm2, (%rdx,%rcx,8)   # store result

        add     $4, %rcx
        dec     %r8
        jnz     .Lmain_loop

.Lrem_setup:
        cmp     %rcx, %rdi
        jle     .Ldone

.Lrem_loop:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmovsd  (%rdx,%rcx,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rcx,8)

        inc     %rcx
        cmp     %rcx, %rdi
        jg      .Lrem_loop

.Ldone:
        vzeroupper
        ret

        .size axpy, .-axpy
