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
            # n-2 is the last valid row index for interior
            # So we need i <= n-2, equivalently i < n-1
            # Let's compute n-1 and compare
            # Actually: interior rows are 1 to n-2 inclusive.
            # So loop while i <= n-2.
            # n-2 = r13 - 2. Compare rbx with r13-2.
            # Simpler: compare rbx < r13 - 1 (since n-2 < n-1)
            # Or: compare (rbx + 2) <= r13, i.e., rbx <= r13 - 2

            # Let's use: if i >= n-1, break (since interior is 1..n-2)
            # n-1 is the first non-interior row from top
            movq    %r13, %rax
            subq    $1, %rax       # rax = n-1
            cmpq    %rax, %rbx
            jae     .Lphase1_done  # if i >= n-1, done with rows

            # Now process row i = rbx
            # For this row, compute pointer to A[i][j] for j=1..n-2
            # Base pointer for row i in A: A + i*n*8
            # We'll iterate j from 1 to n-2

            movq    $1, %rcx       # j = 1

            .Lphase1_col:
                # Check if j <= n-2, i.e., j < n-1
                movq    %r13, %rax
                subq    $1, %rax       # rax = n-1
                cmpq    %rax, %rcx
                jae     .Lphase1_next_row  # if j >= n-1, next row

                # Compute index for A[i][j]
                # linear index = i*n + j
                # We need: A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
                # 
                # Let's compute base = A + (i*n) * 8
                # Then A[i][j] = base + j*8
                # A[i][j-1] = base + (j-1)*8
                # A[i][j+1] = base + (j+1)*8
                # A[i+1][j] = A + ((i+1)*n + j)*8 = base + n*8 + j*8
                # A[i-1][j] = A + ((i-1)*n + j)*8 = base - n*8 + j*8

                # Compute i*n
                imulq   %r13, %rax     # rax = i*n (i is in rbx)
                # Wait, rbx is i. Let me reload.
                movq    %rbx, %rax
                imulq   %r13, %rax     # rax = i*n

                # Pointer to A[i][0] = A + rax*8
                leaq    (%r14, %rax, 8), %r8  # r8 = &A[i][0]

                # Now compute the 5 values
                # A[i][j] is at r8 + j*8
                # Let's set up pointers
                leaq    (%r8, %rcx, 8), %r9   # r9 = &A[i][j]

                # Load the 5 values
                movsd   (%r9), %xmm1          # A[i][j]
                movsd   -8(%r9), %xmm2        # A[i][j-1]
                movsd   8(%r9), %xmm3         # A[i][j+1]
                
                # A[i+1][j]: offset from A[i][j] is +n*8
                # A[i-1][j]: offset from A[i][j] is -n*8
                # n*8 = r13*8
                movq    %r13, %rax
                imulq   $8, %rax              # rax = n*8
                leaq    (%r9, %rax), %r10     # r10 = &A[i+1][j]
                leaq    (%r9, -%rax), %r11    # r11 = &A[i-1][j]

                movsd   (%r10), %xmm4         # A[i+1][j]
                movsd   (%r11), %xmm5         # A[i-1][j]

                # Sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]
                addsd   %xmm2, %xmm1          # xmm1 += A[i][j-1]
                addsd   %xmm3, %xmm1          # xmm1 += A[i][j+1]
                addsd   %xmm4, %xmm1          # xmm1 += A[i+1][j]
                addsd   %xmm5, %xmm1          # xmm1 += A[i-1][j]

                # Multiply by 0.2
                mulsd   %xmm0, %xmm1

                # Store to B[i][j]
                # B pointer for row i: B + i*n*8
                # We already have i*n in a temporary, but let's recompute or save
                # Actually, let's compute B[i][j] pointer
                movq    %rbx, %rax
                imulq   %r13, %rax            # rax = i*n
                leaq    (%r15, %rax, 8), %r8  # r8 = &B[i][0]
                leaq    (%r8, %rcx, 8), %r9   # r9 = &B[i][j]
                movsd   %xmm1, (%r9)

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

                movq    $1, %rcx       # j = 1

                .Lphase2_col:
                    movq    %r13, %rax
                    subq    $1, %rax       # rax = n-1
                    cmpq    %rax, %rcx
                    jae     .Lphase2_next_row

                    # Compute pointers for B[i][j], etc.
                    movq    %rbx, %rax
                    imulq   %r13, %rax     # rax = i*n
                    leaq    (%r15, %rax, 8), %r8   # r8 = &B[i][0]
                    leaq    (%r8, %rcx, 8), %r9    # r9 = &B[i][j]

                    # Load 5 values from B
                    movsd   (%r9), %xmm1          # B[i][j]
                    movsd   -8(%r9), %xmm2        # B[i][j-1]
                    movsd   8(%r9), %xmm3         # B[i][j+1]
                    
                    movq    %r13, %rax
                    imulq   $8, %rax              # rax = n*8
                    leaq    (%r9, %rax), %r10     # r10 = &B[i+1][j]
                    leaq    (%r9, -%rax), %r11    # r11 = &B[i-1][j]

                    movsd   (%r10), %xmm4         # B[i+1][j]
                    movsd   (%r11), %xmm5         # B[i-1][j]

                    # Sum
                    addsd   %xmm2, %xmm1
                    addsd   %xmm3, %xmm1
                    addsd   %xmm4, %xmm1
                    addsd   %xmm5, %xmm1

                    # Multiply by 0.2
                    mulsd   %xmm0, %xmm1

                    # Store to A[i][j]
                    movq    %rbx, %rax
                    imulq   %r13, %rax            # rax = i*n
                    leaq    (%r14, %rax, 8), %r8  # r8 = &A[i][0]
                    leaq    (%r8, %rcx, 8), %r9   # r9 = &A[i][j]
                    movsd   %xmm1, (%r9)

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
