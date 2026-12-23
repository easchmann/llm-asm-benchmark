        .text
        .globl mvt
        .type mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12

        # Preserve n and precompute the vector bound and row stride.
        movq    %rdi, %rbx              # original n
        movq    %rdi, %r12
        andq    $-4, %r12               # nvec = n & ~3
        movq    %rdi, %r11
        shlq    $3, %r11                # row stride = n * 8 bytes

.Lrow_loop:
        vxorpd  %ymm0, %ymm0, %ymm0     # four-lane dot-product accumulator
        vbroadcastsd (%r8), %ymm1       # y_2[i] in every lane
        xorl    %r10d, %r10d            # j = 0

.Lvector_test:
        cmpq    %r12, %r10
        jae     .Lvector_done

        vmovupd (%r9,%r10,8), %ymm2     # A[i,j..j+3]
        vmovupd (%rcx,%r10,8), %ymm3    # y_1[j..j+3]
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        vmovupd (%rdx,%r10,8), %ymm4    # x2[j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2     # A[i,j..j+3] * y_2[i]
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%r10,8)

        addq    $4, %r10
        jmp     .Lvector_test

.Lvector_done:
        # Reduce the four accumulator lanes to one scalar in XMM0.
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

.Lscalar_test:
        cmpq    %rbx, %r10
        jae     .Lrow_done

        vmovsd  (%r9,%r10,8), %xmm2     # A[i,j]
        vmulsd  (%rcx,%r10,8), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        vmovsd  (%rdx,%r10,8), %xmm4
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r10,8)

        incq    %r10
        jmp     .Lscalar_test

.Lrow_done:
        vmovsd  (%rsi), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)           # x1[i] += completed dot product

        addq    %r11, %r9               # next row of A
        addq    $8, %rsi                # next x1 element
        addq    $8, %r8                 # next y_2 element
        decq    %rdi
        jnz     .Lrow_loop

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
