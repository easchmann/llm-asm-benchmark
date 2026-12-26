.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved general-purpose registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Reserve space for alpha and beta (16 bytes)
    subq $16, %rsp
    movsd %xmm0, (%rsp)      # store alpha
    movsd %xmm1, 8(%rsp)     # store beta

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # B
    movq %rcx, %r15          # tmp (unused)
    movq %r8,  %rbx          # x
    movq %r9,  %rbp          # y

    # Initialize row index i = 0
    xorl %eax, %eax

    # rsi = current A row pointer, rdi = current B row pointer
    movq %r13, %rsi
    movq %r14, %rdi

    .Louter_loop:
        cmp %r12, %rax
        jae .Louter_done     # if i >= n, exit

        # reset x pointer to start of vector x
        movq %rbx, %r8

        # zero accumulators for sumA and sumB
        vxorpd %ymm0, %ymm0, %ymm0   # sumA = 0
        vxorpd %ymm1, %ymm1, %ymm1   # sumB = 0

        # vector iterations count = n >> 2
        movq %r12, %rcx
        shrq $2, %rcx

        # if count == 0, skip vector loop
        testq %rcx, %rcx
        jz .Linner_done

        .Linner_loop:
            # Load 4 doubles from A, B, and x
            vmovupd (%rsi), %ymm2
            vmovupd (%rdi), %ymm3
            vmovupd (%r8),  %ymm4

            # A*x and accumulate to sumA
            vmulpd %ymm4, %ymm2, %ymm2
            vaddpd %ymm2, %ymm0, %ymm0

            # B*x and accumulate to sumB
            vmulpd %ymm4, %ymm3, %ymm3
            vaddpd %ymm3, %ymm1, %ymm1

            # Advance pointers by 32 bytes (4 doubles)
            addq $32, %rsi
            addq $32, %rdi
            addq $32, %r8

            decq %rcx
            jnz .Linner_loop

        .Linner_done:
            # Horizontal sum of sumA (ymm0)
            vextractf128 $1, %ymm0, %xmm2
            vaddpd %xmm2, %xmm0, %xmm0
            vunpckhpd %xmm0, %xmm0, %xmm2
            vaddsd %xmm2, %xmm0, %xmm5    # xmm5 = sumA

            # Horizontal sum of sumB (ymm1)
            vextractf128 $1, %ymm1, %xmm3
            vaddpd %xmm3, %xmm1, %xmm1
            vunpckhpd %xmm1, %xmm1, %xmm3
            vaddsd %xmm3, %xmm1, %xmm6    # xmm6 = sumB

            # remainder count = n & 3
            movq %r12, %rdx
            andq $3, %rdx
            jz .Lno_remainder

            .Lremainder_loop:
                movsd (%rsi), %xmm2
                movsd (%r8),  %xmm3
                mulsd %xmm3, %xmm2        # A*x
                addsd %xmm2, %xmm5        # sumA += A*x

                movsd (%rdi), %xmm2
                mulsd %xmm3, %xmm2        # B*x
                addsd %xmm2, %xmm6        # sumB += B*x

                addq $8, %rsi
                addq $8, %rdi
                addq $8, %r8
                decq %rdx
                jnz .Lremainder_loop

        .Lno_remainder:
            # Compute y[i] = alpha*sumA + beta*sumB
            movsd (%rsp), %xmm0          # alpha
            mulsd %xmm5, %xmm0           # alpha * sumA
            movsd 8(%rsp), %xmm1         # beta
            mulsd %xmm6, %xmm1           # beta * sumB
            addsd %xmm1, %xmm0           # final result

            # Store to y[i] = rbp + i*8
            leaq (%rbp,%rax,8), %rdx
            movsd %xmm0, (%rdx)

            # rsi and rdi already point to start of next row
            incq %rax
            jmp .Louter_loop

    .Louter_done:
        vzeroupper

        # Restore stack and callee-saved registers
        addq $16, %rsp
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        popq %rbp
        ret

.size gesummv, .-gesummv
