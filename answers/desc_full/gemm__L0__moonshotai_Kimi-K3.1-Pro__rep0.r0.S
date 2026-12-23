        .text
        .globl  gemm
        .type   gemm, @function

gemm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Preserve arguments in callee-saved registers.
        movq    %rdi, %rbp              # remaining rows / ni
        movq    %rsi, %r14              # nj
        movq    %rdx, %r15              # nk
        movq    %rcx, %rbx              # current C row
        movq    %r8,  %r12              # current A row
        movq    %r9,  %r13              # B base

        # Number of columns handled by the four-wide vector loop.
        movq    %r14, %rdi
        andq    $-4, %rdi

        vbroadcastsd %xmm0, %ymm0       # alpha
        vbroadcastsd %xmm1, %ymm1       # beta

.Lrow_loop:
        # Scale the current C row by beta.
        xorl    %ecx, %ecx              # j

.Lscale_vector:
        cmpq    %rdi, %rcx
        jae     .Lscale_scalar
        vmovupd (%rbx,%rcx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rcx,8)
        addq    $4, %rcx
        jmp     .Lscale_vector

.Lscale_scalar:
        cmpq    %r14, %rcx
        jae     .Lscale_done
        vmovsd  (%rbx,%rcx,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx,%rcx,8)
        incq    %rcx
        jmp     .Lscale_scalar

.Lscale_done:
        movq    %r13, %r10              # current B row
        xorl    %esi, %esi              # k

.Lk_loop:
        cmpq    %r15, %rsi
        jae     .Lrow_done

        # Compute alpha * A[i,k], then broadcast it for the j loop.
        vmovsd  (%r12,%rsi,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm2

        xorl    %ecx, %ecx              # j

.Lupdate_vector:
        cmpq    %rdi, %rcx
        jae     .Lupdate_scalar
        vmovupd (%r10,%rcx,8), %ymm3    # B[k,j:j+4]
        vmovupd (%rbx,%rcx,8), %ymm4    # C[i,j:j+4]
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rbx,%rcx,8)
        addq    $4, %rcx
        jmp     .Lupdate_vector

.Lupdate_scalar:
        cmpq    %r14, %rcx
        jae     .Lk_done
        vmovsd  (%r10,%rcx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%rbx,%rcx,8), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rbx,%rcx,8)
        incq    %rcx
        jmp     .Lupdate_scalar

.Lk_done:
        leaq    (%r10,%r14,8), %r10     # next B row
        incq    %rsi
        jmp     .Lk_loop

.Lrow_done:
        leaq    (%rbx,%r14,8), %rbx     # next C row
        leaq    (%r12,%r15,8), %r12     # next A row
        decq    %rbp
        jnz     .Lrow_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
