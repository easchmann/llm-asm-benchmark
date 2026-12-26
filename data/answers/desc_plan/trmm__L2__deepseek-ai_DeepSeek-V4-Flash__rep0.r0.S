    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A
    # %rcx = B

    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n

    # Precompute strides
    leaq    (%r12,%r12,8), %r13  # n*16? No, we want n*8. Let's use shl.
    movq    %r12, %r8
    shlq    $3, %r8             # n*8 byte stride for B rows

    movq    %rbx, %r9
    shlq    $3, %r9             # m*8 byte stride for A rows

    # Broadcast alpha
    vbroadcastsd %xmm0, %ymm0

    # Process full 4-column chunks
    movq    %r12, %r10
    shrq    $2, %r10            # n_vec
    movq    %r10, %r15          # chunk counter

    xorq    %r13, %r13          # chunk index c=0
    .Lchunk_loop:
        testq   %r15, %r15
        jz      .Lremainder

        # Base pointer for chunk: B + c*4
        movq    %r13, %rax
        shlq    $4, %rax        # c*32
        addq    %rcx, %rax      # b_base
        movq    %rax, %r14      # b_base (preserved)

        # Row loop from i=m-1 down to 0
        movq    %rbx, %r11
        decq    %r11            # i = m-1
    .Lrow_loop:
        # B_i = b_base + i*n*8
        movq    %r11, %rax
        imulq   %r8, %rax
        addq    %r14, %rax
        movq    %rax, %r13      # save B_i

        # Initialize sum with B[i][chunk]
        vmovupd (%r13), %ymm1

        # Inner loop over k from i+1 to m-1
        movq    %r11, %rax
        incq    %rax            # k = i+1
        cmpq    %rbx, %rax
        jge     .Lrow_done

        # A pointer for column i: A[k][i] = A + k*m + i
        imulq   %rbx, %rax      # k*m
        addq    %r11, %rax      # + i
        shlq    $3, %rax
        addq    %rdx, %rax      # A_ptr (this points to A[i+1][i])

        # B pointer for row k: B_k = B + k*n*8 + c*4*8
        # B_k offset from B = k*n*8 + c*32
        movq    %r11, %rcx_temp # need a temp; let's use another register
        # Actually, we need to keep rcx (B pointer) for later. Let's move B to rbp.
        # We haven't saved rbp. Let's just use rcx but save it? 
        # For clarity, I'll use a different approach – keep B in rcx and compute B_k from it.

        # B_k = rcx + k*n*8 + c*32
        movq    %r11, %rax
        incq    %rax            # k = i+1
        imulq   %r8, %rax       # k*n*8
        movq    %r13, %rbp      # save i
        movq    %r14, %rbp      # b_base
        subq    %rcx, %rbp      # b_base - B = c*32
        addq    %rbp, %rax
        addq    %rcx, %rax      # B_k = B + k*n*8 + c*32
        movq    %rax, %r15      # save B_k

        # Inner loop
    .Linner:
        vbroadcastsd (%rax), %ymm3   # a = A[k][i]
        vmovupd (%r15), %ymm4
        vfmadd231pd %ymm3, %ymm4, %ymm1

        # Advance
        addq    %r9, %rax       # A_ptr += m*8
        addq    %r8, %r15       # B_k += n*8

        # Increment k until m
        # We need to track k. Use a counter in a register, e.g., %r10 is n_vec (can't use). 
        # Use %rbp as k counter (we saved i elsewhere).
        # Actually, we can compare current A_ptr to end A column. 
        # But simpler: use a counter register that is caller-saved. Let's use %rsi? But we need n.
        # Let's use %rax as A_ptr, %r15 as B_k. We'll keep a separate counter in %rbp.
        # We saved i in %r11. We can use %rbp (caller-saved) as k counter.
        movq    %r11, %rbp
        addq    $2, %rbp        # start k = i+2 (since we already processed i+1)
        .Linner_loop:
            cmpq    %rbx, %rbp
            jge     .Lrow_done

            vbroadcastsd (%rax), %ymm3
            vmovupd (%r15), %ymm4
            vfmadd231pd %ymm3, %ymm4, %ymm1

            addq    %r9, %rax
            addq    %r8, %r15
            incq    %rbp
            jmp     .Linner_loop

    .Lrow_done:
        # Multiply by alpha
        vmulpd  %ymm0, %ymm1, %ymm1
        # Store back
        vmovupd %ymm1, (%r13)

        # Next i
        decq    %r11
        jns     .Lrow_loop

        # Next chunk
        incq    %r13
        decq    %r15
        jmp     .Lchunk_loop

    .Lremainder:
        # Scalar remainder for n % 4
        movq    %r12, %rax
        andq    $3, %rax
        jz      .Ldone

        movq    %r12, %r10
        subq    %rax, %r10      # start_col = n_vec*4
        # For each remaining column j
        .Lcol_rem:
            # For i from m-1 down to 0
            movq    %rbx, %r11
            decq    %r11
            .Lrow_rem:
                # sum = B[i*n+j]
                movq    %r11, %rax
                imulq   %r12, %rax
                addq    %r10, %rax
                shlq    $3, %rax
                addq    %rcx, %rax
                movsd   (%rax), %xmm1   # load B[i][j]

                # Inner loop over k from i+1 to m-1
                movq    %r11, %rbp
                incq    %rbp
                cmpq    %rbx, %rbp
                jge     .Lrow_rem_done

                # A_ptr = A + k*m + i
                movq    %rbp, %rax
                imulq   %rbx, %rax
                addq    %r11, %rax
                shlq    $3, %rax
                addq    %rdx, %rax

                # B_ptr = B + k*n + j
                movq    %rbp, %rsi
                imulq   %r12, %rsi
                addq    %r10, %rsi
                shlq    $3, %rsi
                addq    %rcx, %rsi

                .Linner_rem:
                    movsd   (%rax), %xmm2   # a = A[k][i]
                    movsd   (%rsi), %xmm3   # b = B[k][j]
                    mulsd   %xmm2, %xmm3
                    addsd   %xmm3, %xmm1

                    addq    %r9, %rax
                    addq    %r8, %rsi
                    incq    %rbp
                    cmpq    %rbx, %rbp
                    jl      .Linner_rem

            .Lrow_rem_done:
                # Multiply by alpha
                mulsd   %xmm0, %xmm1
                # Store back
                movq    %r11, %rax
                imulq   %r12, %rax
                addq    %r10, %rax
                shlq    $3, %rax
                addq    %rcx, %rax
                movsd   %xmm1, (%rax)

                decq    %r11
                jns     .Lrow_rem

            # Next column
            incq    %r10
            cmpq    %r12, %r10
            jl      .Lcol_rem

    .Ldone:
        # Restore and return
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

    .size   trmm, .-trmm
