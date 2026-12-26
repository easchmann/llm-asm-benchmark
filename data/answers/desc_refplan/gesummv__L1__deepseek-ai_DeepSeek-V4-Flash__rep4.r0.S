    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # Check n < 4 -> scalar loop only
    mov     $4, %eax
    cmp     $4, %rdi
    jl      .scalar_all

    # rax = n & -4 (largest multiple of 4 <= n)
    mov     %rdi, %rax
    and     $-4, %rax          # vector count

    # Row loop
    xor     %r10, %r10         # i = 0
    mov     %r8, %r11          # keep x pointer
    .Lrow_loop:
        # Clear accumulators
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # Vector part: j=0..rax-1 step 4
        xor     %r11, %r11
        .Lvec_loop:
            vmovupd (%r8,%r11,8), %ymm4        # x[j..j+3]
            vmovupd (%rsi,%r11,8), %ymm5        # A[i][j..j+3]
            vmulpd  %ymm4, %ymm5, %ymm5
            vaddpd  %ymm5, %ymm2, %ymm2

            vmovupd (%rdx,%r11,8), %ymm5        # B[i][j..j+3]
            vmulpd  %ymm4, %ymm5, %ymm5
            vaddpd  %ymm5, %ymm3, %ymm3

            add     $4, %r11
            cmp     %rax, %r11
            jl      .Lvec_loop

        # Reduce ymm2 and ymm3 to scalar
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2   # scalar sumA in xmm2[0] (low 64-bit)

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3   # scalar sumB in xmm3[0]

        # Scalar tail for remaining columns
        mov     %rax, %r11
        .Lscalar_tail:
            cmp     %rdi, %r11
            jge     .Lstore

            movsd   (%r8,%r11,8), %xmm4
            movsd   (%rsi,%r11,8), %xmm5
            mulsd   %xmm4, %xmm5
            addsd   %xmm5, %xmm2

            movsd   (%rdx,%r11,8), %xmm5
            mulsd   %xmm4, %xmm5
            addsd   %xmm5, %xmm3

            inc     %r11
            jmp     .Lscalar_tail

        .Lstore:
            # tmp[i] = sumA
            movsd   %xmm2, (%rcx,%r10,8)
            # y[i] = alpha*sumA + beta*sumB
            vmovsd  %xmm0, %xmm4          # alpha
            vmulsd  %xmm2, %xmm4, %xmm4
            vmovsd  %xmm1, %xmm5          # beta
            vmulsd  %xmm3, %xmm5, %xmm5
            vaddsd  %xmm4, %xmm5, %xmm5
            vmovsd  %xmm5, (%r9,%r10,8)

            # Advance row pointers by 8*n
            mov     %rdi, %r11
            shl     $3, %r11              # 8*n
            add     %r11, %rsi
            add     %r11, %rdx

            inc     %r10
            cmp     %rdi, %r10
            jl      .Lrow_loop

        vzeroupper
        ret

    # Fully scalar version for n < 4
    .scalar_all:
        xor     %r10, %r10         # i = 0
    .Lscalar_row:
        xorpd   %xmm2, %xmm2       # sumA
        xorpd   %xmm3, %xmm3       # sumB
        xor     %r11, %r11         # j = 0
    .Lscalar_inner:
        cmp     %rdi, %r11
        jge     .Lscalar_store
        movsd   (%r8,%r11,8), %xmm4
        movsd   (%rsi,%r11,8), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2
        movsd   (%rdx,%r11,8), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm3
        inc     %r11
        jmp     .Lscalar_inner

    .Lscalar_store:
        movsd   %xmm2, (%rcx,%r10,8)
        vmovsd  %xmm0, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm1, %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9,%r10,8)

        mov     %rdi, %r11
        shl     $3, %r11
        add     %r11, %rsi
        add     %r11, %rdx

        inc     %r10
        cmp     %rdi, %r10
        jl      .Lscalar_row

    vzeroupper
    ret
    .size   gesummv, .-gesummv
