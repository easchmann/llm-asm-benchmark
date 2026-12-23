    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
Lc_02:
    .double 0.2

    .section .text
jacobi2d:
    pushq %rbx
    pushq %r12

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Load 0.2 into ymm15
    vzeroupper
    vmovsd Lc_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Total half-steps = 2 * tsteps
    leaq (%rdi, %rdi), %r13    # r13 = 2 * tsteps

    # 8 * n
    movq %rsi, %rax
    imulq $8, %rax
    movq %rax, %rbx             # rbx = 8 * n, also used for row pointer increments

    # vec_end = 1 + ((n - 2) & -4)
    movq %rsi, %rax
    decq %rax                   # n - 1
    decq %rax                   # n - 2
    andq $-4, %rax              # (n - 2) & -4
    incq %rax                   # 1 + ((n - 2) & -4)
    movq %rax, %r14             # r14 = vec_end

    # n - 1
    decq %rsi                   # rsi = n - 1

    # Row counter
    movq %r14, %r15             # not used for row counter, just a placeholder
    movq %rsi, %r15             # r15 = n - 1, but we need n - 2 for row count
    decq %r15                   # r15 = n - 2, row loop count

    .Louter_loop:
        # Set up row pointers for this half-step
        # rdx = source, rcx = destination
        # For row i=1:
        #   rbx should be overwritten as source row i-1 pointer
        #   Let's use different registers:
        #   r12 = src row i-1
        #   r10 = src row i (not callee-saved, ok)
        #   r11 = src row i+1 (not callee-saved, ok)
        #   r11 is used, let's use r8, r9, r10, r11, r12

        # Actually, let me reassign:
        # r12 = src row i-1
        # r10 = src row i
        # r11 = src row i+1
        # r9  = dst row i
        # r8  = row index counter (1 to n-2)

        # But r8 and r9 and r10 and r11 are not callee-saved, that's fine.
        # rbx is 8*n, we already saved it.
        # r12 is callee-saved, we pushed it.

        movq %rdx, %r12
        movq %rbx, %rax         # 8*n
        leaq (%rdx, %rax), %r10
        leaq (%r10, %rax), %r11
        leaq (%rcx, %rax), %r9

        # Row loop counter
        movq %r15, %r8          # r8 = n - 2

        .Lrow_loop:
            # Vector part
            movq $1, %rax       # rax = j, start at 1

            .Lvec_loop:
                # offset = 8 * j
                movq %rax, %rcx
                imulq $8, %rcx

                # Load centre, left, right from src row i
                vmovupd (%r10, %rcx), %ymm0
                vmovupd -8(%r10, %rcx), %ymm1
                vmovupd 8(%r10, %rcx), %ymm2

                # Sum: centre + left + right
                vaddpd %ymm1, %ymm0, %ymm0
                vaddpd %ymm2, %ymm0, %ymm0

                # Add src row i+1
                vmovupd (%r11, %rcx), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0

                # Add src row i-1
                vmovupd (%r12, %rcx), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0

                # Multiply by 0.2
                vmulpd %ymm15, %ymm0, %ymm0

                # Store to dst row i
                vmovupd %ymm0, (%r9, %rcx)

                addq $4, %rax
                cmpq %r14, %rax
                jl .Lvec_loop

            # Scalar part: j from rax while j < n-1 (which is rsi)
            .Lscal_loop:
                cmpq %rsi, %rax
                jge .Lscal_done

                movq %rax, %rcx
                imulq $8, %rcx

                vmovsd (%r10, %rcx), %xmm0
                vmovsd -8(%r10, %rcx), %xmm1
                vmovsd 8(%r10, %rcx), %xmm2
                vmovsd (%r11, %rcx), %xmm3
                vmovsd (%r12, %rcx), %xmm4

                addsd %xmm1, %xmm0
                addsd %xmm2, %xmm0
                addsd %xmm3, %xmm0
                addsd %xmm4, %xmm0

                vmulpd %xmm15, %xmm0, %xmm0
                vmovsd %xmm0, (%r9, %rcx)

                incq %rax
                jmp .Lscal_loop
            .Lscal_done:

            # Advance row pointers
            addq %rbx, %r12
            addq %rbx, %r10
            addq %rbx, %r11
            addq %rbx, %r9

            # Decrement row counter
            decq %r8
            jnz .Lrow_loop

        # Swap source and destination
        xchgq %rdx, %rcx

        # Decrement half-step counter
        decq %r13
        jne .Louter_loop

    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d
