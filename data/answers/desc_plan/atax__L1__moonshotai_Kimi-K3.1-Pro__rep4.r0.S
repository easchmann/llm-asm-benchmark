        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx

        # rbx = n rounded down to a multiple of four.
        movq    %rsi, %rbx
        andq    $-4, %rbx

        # r11 = row stride in bytes (8 * n).
        leaq    (, %rsi, 8), %r11

        # Initialize all n elements of y to zero.
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %r10d, %r10d

.Linit_vector_test:
        cmpq    %rbx, %r10
        jge     .Linit_scalar_test
        vmovupd %ymm0, (%r8, %r10, 8)
        addq    $4, %r10
        jmp     .Linit_vector_test

.Linit_scalar_test:
        cmpq    %rsi, %r10
        jge     .Linit_done
        vmovsd  %xmm0, (%r8, %r10, 8)
        incq    %r10
        jmp     .Linit_scalar_test

.Linit_done:
        # rax = row index i; rdx advances through the rows of A.
        xorl    %eax, %eax

.Lrow_loop:
        # First pass over the row: compute tmp[i] = A[i,:] dot x.
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %r10d, %r10d

.Ldot_vector_test:
        cmpq    %rbx, %r10
        jge     .Ldot_reduce
        vmovupd (%rdx, %r10, 8), %ymm1
        vmovupd (%rcx, %r10, 8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .Ldot_vector_test

.Ldot_reduce:
        # Reduce the four accumulator lanes to the low lane of xmm0.
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

.Ldot_scalar_test:
        cmpq    %rsi, %r10
        jge     .Ldot_done
        vmovsd  (%rdx, %r10, 8), %xmm1
        vmulsd  (%rcx, %r10, 8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r10
        jmp     .Ldot_scalar_test

.Ldot_done:
        vmovsd  %xmm0, (%r9, %rax, 8)

        # Broadcast tmp[i] for the vectorized y update.  The scalar
        # value remains in xmm0 for the tail.
        vbroadcastsd (%r9, %rax, 8), %ymm3
        xorl    %r10d, %r10d

        # Second pass: y[j] += A[i,j] * tmp[i].
.Ly_vector_test:
        cmpq    %rbx, %r10
        jge     .Ly_scalar_test
        vmovupd (%rdx, %r10, 8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r8, %r10, 8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8, %r10, 8)
        addq    $4, %r10
        jmp     .Ly_vector_test

.Ly_scalar_test:
        cmpq    %rsi, %r10
        jge     .Lrow_done
        vmovsd  (%rdx, %r10, 8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r8, %r10, 8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8, %r10, 8)
        incq    %r10
        jmp     .Ly_scalar_test

.Lrow_done:
        addq    %r11, %rdx
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lrow_loop

        vzeroupper
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
