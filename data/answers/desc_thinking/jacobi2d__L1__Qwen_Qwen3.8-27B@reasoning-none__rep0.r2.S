# x86-64 AT&T syntax, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
.LC0:
    .quad   0x3FC999999999999A  # 0.2

    .section .text

jacobi2d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Arguments
    movq    %rdi, %r12   # r12 = tsteps
    movq    %rsi, %r13   # r13 = n
    movq    %rdx, %r14   # r14 = A
    movq    %rcx, %r15   # r15 = B

    # Load 0.2 into xmm0
    movsd   .LC0(%rip), %xmm0

    # Precompute n*8 (row stride in bytes)
    movq    %r13, %r8
    imulq   $8, %r8      # r8 = n * 8

    # Main loop over tsteps
    .Louter_loop:
        cmpq    $0, %r12
        je      .Ldone

        # --- Phase 1: compute B from A ---
        # For i = 1 to n-2:
        #   For j = 1 to n-2:
        #     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])

        movq    $1, %rbx           # i = 1

        .Lphase1_row:
            # Check if i <= n-2, i.e., i < n-1
            movq    %r13, %rax
            subq    $1, %rax       # rax = n-1
            cmpq    %rax, %rbx
            jae     .Lphase1_done  # if i >= n-1, done with rows

            # Compute pointer to A[i][0]
            movq    %rbx, %rax
            imulq   %r13, %rax     # rax = i*n
            leaq    (%r14, %rax, 8), %r9  # r9 = &A[i][0]

            # Compute n*8 offset for row pointers
            # We already have r8 = n*8

            # j loop
            movq    $1, %rcx       # j = 1

            .Lphase1_col:
                # Check if j <= n-2, i.e., j < n-1
                movq    %r13, %rax
                subq    $1, %rax       # rax = n-1
                cmpq    %rax, %rcx
                jae     .Lphase1_next_row  # if j >= n-1, next row

                # r9 = &A[i][0]
                # &A[i][j] = r9 + j*8
                leaq    (%r9, %rcx, 8), %rax   # rax = &A[i][j]

                # Load the 5 values
                movsd   (%rax), %xmm1          # A[i][j]
                movsd   -8(%rax), %xmm2        # A[i][j-1]
                movsd   8(%rax), %xmm3         # A[i][j+1]

                # A[i+1][j] is at rax + r8 (r8 = n*8)
                movq    %rax, %rbx2
                addq    %r8, %rbx2             # rbx2 = &A[i+1][j]
                movsd   (%rbx2), %xmm4         # A[i+1][j]

                # A[i-1][j] is at rax - r8
                movq    %rax, %rbx2
                subq    %r8, %rbx2             # rbx2 = &A[i-1][j]
                movsd   (%rbx2), %xmm5         # A[i-1][j]

                # Sum
                addsd   %xmm2, %xmm1
                addsd   %xmm3, %xmm1
                addsd   %xmm4, %xmm1
                addsd   %xmm5, %xmm1

                # Multiply by 0.2
                mulsd   %xmm0, %xmm1

                # Store to B[i][j]
                # &B[i][j] = B + (i*n + j)*8
                # We have i*n in rax from earlier, but let's recompute cleanly
                # Actually, let's use the same approach:
                # &B[i][0] = B + i*n*8
                movq    %rbx, %rax
                imulq   %r13, %rax     # rax = i*n
                leaq    (%r15, %rax, 8), %r9  # r9 = &B[i][0]
                leaq    (%r9, %rcx, 8), %rax   # rax = &B[i][j]
                movsd   %xmm1, (%rax)

                # Next column
                incq    %rcx
                jmp     .Lphase1_col

            .Lphase1_next_row:
                # Next row
                incq    %rbx
                jmp     .Lphase1_row

        .Lphase1_done:
            # --- Phase 2: compute A from B ---
            # For i = 1 to n-2:
            #   For j = 1 to n-2:
            #     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])

            movq    $1, %rbx           # i = 1

            .Lphase2_row:
                movq    %r13, %rax
                subq    $1, %rax       # rax = n-1
                cmpq    %rax, %rbx
                jae     .Lphase2_done  # if i >= n-1, done with rows

                # Compute pointer to B[i][0]
                movq    %rbx, %rax
                imulq   %r13, %rax     # rax = i*n
                leaq    (%r15, %rax, 8), %r9  # r9 = &B[i][0]

                # j loop
                movq    $1, %rcx       # j = 1

                .Lphase2_col:
                    # Check if j <= n-2, i.e., j < n-1
                    movq    %r13, %rax
                    subq    $1, %rax       # rax = n-1
                    cmpq    %rax, %rcx
                    jae     .Lphase2_next_row

                    # r9 = &B[i][0]
                    # &B[i][j] = r9 + j*8
                    leaq    (%r9, %rcx, 8), %rax   # rax = &B[i][j]

                    # Load 5 values from B
                    movsd   (%rax), %xmm1          # B[i][j]
                    movsd   -8(%rax), %xmm2        # B[i][j-1]
                    movsd   8(%rax), %xmm3         # B[i][j+1]

                    # B[i+1][j] is at rax + r8
                    movq    %rax, %rbx2
                    addq    %r8, %rbx2             # rbx2 = &B[i+1][j]
                    movsd   (%rbx2), %xmm4         # B[i+1][j]

                    # B[i-1][j] is at rax - r8
                    movq    %rax, %rbx2
                    subq    %r8, %rbx2             # rbx2 = &B[i-1][j]
                    movsd   (%rbx2), %xmm5         # B[i-1][j]

                    # Sum
                    addsd   %xmm2, %xmm1
                    addsd   %xmm3, %xmm1
                    addsd   %xmm4, %xmm1
                    addsd   %xmm5, %xmm1

                    # Multiply by 0.2
                    mulsd   %xmm0, %xmm1

                    # Store to A[i][j]
                    # &A[i][j] = A + (i*n + j)*8
                    movq    %rbx, %rax
                    imulq   %r13, %rax     # rax = i*n
                    leaq    (%r14, %rax, 8), %r9  # r9 = &A[i][0]
                    leaq    (%r9, %rcx, 8), %rax   # rax = &A[i][j]
                    movsd   %xmm1, (%rax)

                    incq    %rcx
                    jmp     .Lphase2_col

                .Lphase2_next_row:
                    incq    %rbx
                    jmp     .Lphase2_row

            .Lphase2_done:
            # Decrement tsteps
            decq    %r12
            jmp     .Louter_loop

        .Ldone:
            # Restore registers
            popq    %r15
            popq    %r14
            popq    %r13
            popq    %r12
            popq    %rbx
            popq    %rbp
            ret

    .size jacobi2d, .-jacobi2d
