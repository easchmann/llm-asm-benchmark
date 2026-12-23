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
    vmovsd Lc_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Total half-steps = 2 * tsteps
    leaq (%rdi, %rdi), %r13    # r13 = 2 * tsteps

    # 8 * n
    movq %rsi, %rax
    imulq $8, %rax
    movq %rax, %rbx             # rbx = 8 * n

    # vec_end = 1 + ((n - 2) & -4)
    movq %rsi, %rax
    decq %rax                   # n - 1
    decq %rax                   # n - 2
    andq $-4, %rax              # (n - 2) & -4
    incq %rax                   # 1 + ((n - 2) & -4)
    movq %rax, %r14             # r14 = vec_end

    # n - 1 for scalar loop bound
    decq %rsi                   # rsi = n - 1

    # Number of interior rows = n - 2
    movq %rsi, %r15
    decq %r15                   # r15 = n - 2

    .Louter_loop:
        # Set up row pointers for this half-step
        # rdx = source base, rcx = destination base
        # For row i=1:
        #   src row i-1 = rdx + 0
        #   src row i   = rdx + 8*n
        #   src row i+1 = rdx + 16*n
        #   dst row i   = rcx + 8*n

        movq %rdx, %r12         # r12 = src row i-1 (row 0)
        leaq (%rdx, %rbx), %r10 # r10 = src row i (row 1)
        leaq (%r10, %rbx), %r11 # r11 = src row i+1 (row 2)
        leaq (%rcx, %rbx), %r9  # r9 = dst row i (row 1)

        # Row loop: iterate n-2 times (rows 1 to n-2)
        movq %r15, %r8          # r8 = n - 2 (row counter)

        .Lrow_loop:
            # Vector part: j from 1 to vec_end - 1, step 4
            movq $1, %rax       # j = 1

            .Lvec_loop:
                movq %rax, %rcx
                imulq $8, %rcx  # offset = 8 * j

                # Load centre (row i, col j)
                vmovupd (%r10, %rcx), %ymm0
                # Load left (row i, col j-1)
                vmovupd -8(%r10, %rcx), %ymm1
                # Load right (row i, col j+1)
                vmovupd 8(%r10, %rcx), %ymm2

                # sum = centre + left + right
                vaddpd %ymm1, %ymm0, %ymm0
                vaddpd %ymm2, %ymm0, %ymm0

                # Add row i+1 (col j)
                vmovupd (%r11, %rcx), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0

                # Add row i-1 (col j)
                vmovupd (%r12, %rcx), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0

                # Multiply by 0.2
                vmulpd %ymm15, %ymm0, %ymm0

                # Store to dst row i
                vmovupd %ymm0, (%r9, %rcx)

                addq $4, %rax
                cmpq %r14, %rax
                jl .Lvec_loop

            # Scalar part: j from rax to n-2 (inclusive)
            .Lscal_loop:
                cmpq %rsi, %rax
                jge .Lscal_done

                movq %rax, %rcx
                imulq $8, %rcx  # offset = 8 * j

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

            # Advance row pointers by 8*n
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
