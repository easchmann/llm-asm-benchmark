        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        # Arguments:
        #   rdi = n, rsi = x1, rdx = x2
        #   rcx = y_1, r8 = y_2, r9 = A
        #
        # Process one row of A at a time.  The row contributes to
        # x1[i], while broadcasting y_2[i] allows the same row to
        # update all of x2 with unit-stride accesses.

        xorl    %r10d, %r10d            # i = 0
        movq    %r9, %r11               # r11 = current row of A
        movq    %rdi, %r9
        andq    $-4, %r9                # r9 = n rounded down to a multiple of 4

.Lrow_loop:
        vxorpd  %ymm0, %ymm0, %ymm0     # vector dot-product accumulator
        vbroadcastsd (%r8,%r10,8), %ymm4  # y_2[i] in all four lanes
        xorl    %eax, %eax              # j = 0

.Lvector_loop:
        cmpq    %r9, %rax
        jae     .Lvector_done

        vmovupd (%r11,%rax,8), %ymm1    # A[i,j .. j+3]
        vmovupd (%rcx,%rax,8), %ymm2    # y_1[j .. j+3]
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmulpd  %ymm4, %ymm1, %ymm1     # A[i,j .. j+3] * y_2[i]
        vmovupd (%rdx,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)

        addq    $4, %rax
        jmp     .Lvector_loop

.Lvector_done:
        # Horizontally sum the four double-precision accumulator lanes.
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
        cmpq    %rdi, %rax
        jae     .Lrow_done

        vmovsd  (%r11,%rax,8), %xmm1    # A[i,j]
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)

        incq    %rax
        jmp     .Lscalar_loop

.Lrow_done:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)

        leaq    (%r11,%rdi,8), %r11     # advance to the next row of A
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow_loop

        vzeroupper
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
