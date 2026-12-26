        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # rdi = n, rsi = x1, rdx = x2
        # rcx = y_1, r8 = y_2, r9 = A
        testq   %rdi, %rdi
        jle     .Ldone
        xorl    %r10d, %r10d             # i = 0

.Lrow:
        # Process A[i,*].  Besides computing the dot product for x1[i],
        # add A[i,j] * y_2[i] to every x2[j].
        vbroadcastsd (%r8,%r10,8), %ymm4

        vxorpd  %ymm0, %ymm0, %ymm0       # Four dot-product accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %r11d, %r11d             # j = 0

.Lvec16_test:
        leaq    16(%r11), %rax
        cmpq    %rdi, %rax
        jg      .Lvec16_done

        vmovupd (%r9,%r11,8), %ymm5
        vmulpd  (%rcx,%r11,8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  (%rdx,%r11,8), %ymm6, %ymm6
        vmovupd %ymm6, (%rdx,%r11,8)

        vmovupd 32(%r9,%r11,8), %ymm5
        vmulpd  32(%rcx,%r11,8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  32(%rdx,%r11,8), %ymm6, %ymm6
        vmovupd %ymm6, 32(%rdx,%r11,8)

        vmovupd 64(%r9,%r11,8), %ymm5
        vmulpd  64(%rcx,%r11,8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  64(%rdx,%r11,8), %ymm6, %ymm6
        vmovupd %ymm6, 64(%rdx,%r11,8)

        vmovupd 96(%r9,%r11,8), %ymm5
        vmulpd  96(%rcx,%r11,8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  96(%rdx,%r11,8), %ymm6, %ymm6
        vmovupd %ymm6, 96(%rdx,%r11,8)

        addq    $16, %r11
        jmp     .Lvec16_test

.Lvec16_done:
.Lvec4_test:
        leaq    4(%r11), %rax
        cmpq    %rdi, %rax
        jg      .Lreduce

        vmovupd (%r9,%r11,8), %ymm5
        vmulpd  (%rcx,%r11,8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  (%rdx,%r11,8), %ymm6, %ymm6
        vmovupd %ymm6, (%rdx,%r11,8)

        addq    $4, %r11
        jmp     .Lvec4_test

.Lreduce:
        # Horizontally reduce the four accumulators into xmm0[0].
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_test:
        cmpq    %rdi, %r11
        jge     .Lrow_done

        vmovsd  (%r9,%r11,8), %xmm1
        vmulsd  (%rcx,%r11,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmulsd  %xmm4, %xmm1, %xmm2
        vaddsd  (%rdx,%r11,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%r11,8)

        incq    %r11
        jmp     .Lscalar_test

.Lrow_done:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)

        movq    %rdi, %rax
        salq    $3, %rax
        addq    %rax, %r9                # Advance to the next row of A
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
