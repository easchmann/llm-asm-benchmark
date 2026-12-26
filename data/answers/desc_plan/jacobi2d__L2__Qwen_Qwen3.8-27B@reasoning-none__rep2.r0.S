    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
.Lconst_02:
    .double 0.2

    .text
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r14    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %rbx    # A
    movq    %rcx, %r12    # B

    # stride = n * 8
    leaq    (%rsi, %rsi, 7), %r11  # n*8
    # inner count
    leaq    -2(%r13), %r15         # n-2

    # If tsteps <= 0, return (though spec says >= 1)
    testq   %r14, %r14
    je      .Lend_cleanup

    # Load 0.2 into ymm0 (broadcast) and xmm1 (for scalar)
    vmovsd  .Lconst_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0
    # Keep xmm1 = 0.2 for scalar remainder
    vmovsd  .Lconst_02(%rip), %xmm1

.Lstep_loop:
    # ---- Sub-step 1: B[i][j] from A ----
    movq    $1, %r8       # i = 1
    movq    %rbx, %r9     # base_A_row = A + 1*stride
    # But we need row i, so start with A + 1*stride
    leaq    (%rbx, %r11), %r9   # A + 1*stride

    .Ls1_row:
        # r9 = pointer to A[i][0]
        # r10 = pointer to A[i-1][0] = r9 - stride
        leaq    -%r11(%r9), %r10
        # r11 is stride, but we need r11 for stride... use different reg
        # Actually let's use r11 for stride consistently
        # Re-do: r10 = A[i-1][0]
        leaq    -8*4(%r9), %r10  # this is wrong, stride is r11

        # Let me redo with cleaner register usage
        # We need: row_i = A[i][0], row_im1 = A[i-1][0], row_ip1 = A[i+1][0]
        # and B row for store
        # Let's use:
        #   %r8 = i
        #   %r9 = A + i*stride (row i of A)
        #   %r10 = A + (i-1)*stride
        #   %r11 = stride (keep this!)
        #   %r12 = B base
        #   %r13 = n
        #   %r14 = tsteps
        #   %r15 = n-2 (inner count)

        # For each row i:
        #   row_A = A + i*stride
        #   row_A_up = row_A - stride
        #   row_A_down = row_A + stride
        #   row_B = B + i*stride

        # We'll compute row_A on the fly

        # Current i is in %r8, starting at 1
        # row_A = A + i*stride. Since i starts at 1 and increments, we can just add stride each time.
        # Initialize: row_A = A + stride (for i=1)
        # This is already in %r9

        # Compute up and down pointers
        leaq    -%r11(%r9), %r10   # A[i-1][0]
        leaq    %r11(%r9), %rcx    # A[i+1][0]  -- using %rcx as temp (caller-saved)

        # B row pointer
        leaq    (%r12, %r11), %rdx # B + i*stride (i=1 initially)

        # Inner loop over j
        # Vectorized part: process 4 at a time
        # j starts at 1
        movq    $1, %rax           # j = 1

        # Full 4-wide chunks: while j + 3 <= n-2, i.e., j <= n-5 = r15 - 2
        # Number of full chunks = (n-2) / 4
        # Let's compute: full_chunks = (r15) / 4, rem = r15 % 4
        movq    %r15, %rsi
        andq    $3, %rsi           # rem = (n-2) & 3
        subq    %rsi, %r15         # temporarily... no, let's save rem
        # Actually, let me just use a simple while loop

        # Simple approach: loop j from 1 to n-2
        # If 4-wide possible, do vector; else scalar
        # For simplicity and correctness, let's do:
        #   vec_j = 1
        #   while vec_j + 3 <= n-2: vectorize 4 elements starting at vec_j; vec_j += 4
        #   then scalar for remaining

        movq    %r15, %rdi         # limit = n-2
        addq    $3, %rdi           # vec_j + 3 <= n-2 => vec_j <= n-5
        # Actually: vec_j <= n-2-3 = n-5
        subq    $3, %rdi           # rdi = n-2-3 = n-5
        # Wait: we need vec_j + 3 <= n-2, so vec_j <= n-5
        # rdi = n-5

        leaq    -5(%r13), %rdi     # n-5

        .Ls1_vec:
            cmpq    %rax, %rdi
            ja      .Ls1_scalar
            # Vectorize 4 elements at column j=rax
            # Pointers:
            #   center: r9 + rax*8
            #   left:   r9 + (rax-1)*8
            #   right:  r9 + (rax+1)*8
            #   up:     r10 + rax*8
            #   down:   rcx + rax*8

            # Compute base offset = rax * 8
            leaq    (%rax, %rax, 7), %rsi   # rax*8

            # Load 4 doubles
            vmovupd (%r9, %rsi), %ymm1       # A[i][j..j+3]
            vmovupd -8(%r9, %rsi), %ymm2     # A[i][j-1..j+2]
            vmovupd 8(%r9, %rsi), %ymm3      # A[i][j+1..j+4]
            vmovupd (%r10, %rsi), %ymm4      # A[i-1][j..j+3]
            vmovupd (%rcx, %rsi), %ymm5      # A[i+1][j..j+3]

            # Sum all 5
            vaddpd  %ymm2, %ymm1, %ymm1
            vaddpd  %ymm3, %ymm1, %ymm1
            vaddpd  %ymm4, %ymm1, %ymm1
            vaddpd  %ymm5, %ymm1, %ymm1

            # Multiply by 0.2
            vmulpd  %ymm0, %ymm1, %ymm1

            # Store to B[i][j..j+3]
            vmovupd %ymm1, (%rdx, %rsi)

            # Advance j by 4
            leaq    $4(%rax), %rax
            jmp     .Ls1_vec

        .Ls1_scalar:
            # Handle remaining elements from j = rax to n-2
            cmpq    %r15, %rax
            ja      .Ls1_row_done
            .Ls1_scalar_inner:
                # Scalar compute at j = rax
                leaq    (%rax, %rax, 7), %rsi   # j*8

                movsd   (%r9, %rsi), %xmm2
                movsd   -8(%r9, %rsi), %xmm3
                movsd   8(%r9, %rsi), %xmm4
                movsd   (%r10, %rsi), %xmm5
                movsd   (%rcx, %rsi), %xmm6

                addsd   %xmm3, %xmm2
                addsd   %xmm4, %xmm2
                addsd   %xmm5, %xmm2
                addsd   %xmm6, %xmm2
                mulsd   %xmm1, %xmm2

                movsd   %xmm2, (%rdx, %rsi)

                leaq    $1(%rax), %rax
                cmpq    %r15, %rax
                jbe     .Ls1_scalar_inner
            .Ls1_row_done:

        # Next row
        leaq    %r11(%r9), %r9      # A row += stride
        leaq    %r11(%r10), %r10    # A up row += stride
        leaq    %r11(%rcx), %rcx    # A down row += stride
        leaq    %r11(%rdx), %rdx    # B row += stride
        leaq    $1(%r8), %r8
        cmpq    %r15, %r8
        jbe     .Ls1_row

    # ---- Sub-step 2: A[i][j] from B ----
    movq    $1, %r8
    leaq    (%r12, %r11), %r9       # B + 1*stride (row 1 of B)

    .Ls2_row:
        leaq    -%r11(%r9), %r10   # B[i-1][0]
        leaq    %r11(%r9), %rcx    # B[i+1][0]
        leaq    (%rbx, %r11), %rdx # A + i*stride

        movq    $1, %rax
        leaq    -5(%r13), %rdi     # n-5

        .Ls2_vec:
            cmpq    %rax, %rdi
            ja      .Ls2_scalar
            leaq    (%rax, %rax, 7), %rsi

            vmovupd (%r9, %rsi), %ymm1
            vmovupd -8(%r9, %rsi), %ymm2
            vmovupd 8(%r9, %rsi), %ymm3
            vmovupd (%r10, %rsi), %ymm4
            vmovupd (%rcx, %rsi), %ymm5

            vaddpd  %ymm2, %ymm1, %ymm1
            vaddpd  %ymm3, %ymm1, %ymm1
            vaddpd  %ymm4, %ymm1, %ymm1
            vaddpd  %ymm5, %ymm1, %ymm1
            vmulpd  %ymm0, %ymm1, %ymm1
            vmovupd %ymm1, (%rdx, %rsi)

            leaq    $4(%rax), %rax
            jmp     .Ls2_vec

        .Ls2_scalar:
            cmpq    %r15, %rax
            ja      .Ls2_row_done
            .Ls2_scalar_inner:
                leaq    (%rax, %rax, 7), %rsi
                movsd   (%r9, %rsi), %xmm2
                movsd   -8(%r9, %rsi), %xmm3
                movsd   8(%r9, %rsi), %xmm4
                movsd   (%r10, %rsi), %xmm5
                movsd   (%rcx, %rsi), %xmm6

                addsd   %xmm3, %xmm2
                addsd   %xmm4, %xmm2
                addsd   %xmm5, %xmm2
                addsd   %xmm6, %xmm2
                mulsd   %xmm1, %xmm2

                movsd   %xmm2, (%rdx, %rsi)

                leaq    $1(%rax), %rax
                cmpq    %r15, %rax
                jbe     .Ls2_scalar_inner
            .Ls2_row_done:

        leaq    %r11(%r9), %r9
        leaq    %r11(%r10), %r10
        leaq    %r11(%rcx), %rcx
        leaq    %r11(%rdx), %rdx
        leaq    $1(%r8), %r8
        cmpq    %r15, %r8
        jbe     .Ls2_row

    # End of step
    decq    %r14
    jne     .Lstep_loop

.Lend_cleanup:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
