    .section .rodata
    .align 32
point_two:
    .double 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r13          # r13 = n
    leaq    -2(%r13), %r14      # r14 = n - 2  (inner dimension)
    movq    %r13, %rax
    shlq    $3, %rax            # rax = n*8 (row stride in bytes)

    # Main loop tsteps times
    movq    %rdi, %r15          # r15 = tsteps counter
test_loop:
    testq   %r15, %r15
    jz      done

    # Step 1: compute B from A
    # for i = 1..n-2
    movq    $1, %r8             # i index
step_A_to_B:
    cmpq    %r14, %r8
    jg      step_A_to_B_done

    # pointer to row i of A: A + i*n*8 + 8 (skip col0)
    movq    %rdx, %rbx          # rbx = A
    imulq   %rax, %r8           # r8 = i*n*8
    addq    %r8, %rbx           # rbx = A + i*n*8
    addq    $8, %rbx            # rbx = A + i*n*8 + 8 (j=1)

    # pointer to row i of B: B + i*n*8 + 8
    movq    %rcx, %r12
    addq    %r8, %r12
    addq    $8, %r12

    # vector loop, j=1..n-9 (8 doubles)
    xorq    %r9, %r9            # j offset (0-based from j=1)
    movq    %r14, %r10
    subq    $8, %r10            # r10 = n-10 (last j_start for vector)
    jle     vector_done_A       # if n-10 <= 0, skip

vector_loop_A:
    cmpq    %r10, %r9
    jg      vector_done_A

    # load A[i][j..j+7] (center)
    vmovupd (%rbx,%r9,8), %ymm0
    # load A[i][j-1..j+6]
    vmovupd -8(%rbx,%r9,8), %ymm1
    # load A[i][j+1..j+8]
    vmovupd 8(%rbx,%r9,8), %ymm2
    # load A[i-1][j..j+7] (if i>1)
    cmpq    $1, %r8
    je      skip_up_A
    vmovupd -%rax(%rbx,%r9,8), %ymm3
    jmp     got_up_A
skip_up_A:
    vmovupd %ymm0, %ymm3        # dummy for boundary
got_up_A:
    # load A[i+1][j..j+7] (if i<n-2)
    cmpq    %r14, %r8
    je      skip_down_A
    vmovupd (%rbx,%r9,8), %ymm4  # placeholder, replaced below
    vmovupd (%rbx,%r9,8), %ymm4   # fix: need offset +rax
    vmovupd %rax(%rbx,%r9,8), %ymm4
    jmp     got_down_A
skip_down_A:
    vmovupd %ymm0, %ymm4
got_down_A:

    # sum: ymm0+ymm1+ymm2+ymm3+ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # multiply by 0.2
    vmovupd point_two(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    # store to B[i][j..j+7]
    vmovupd %ymm0, (%r12,%r9,8)

    addq    $8, %r9
    jmp     vector_loop_A

vector_done_A:
    # scalar remainder: j from r9+1 to n-2 (1-based)
    cmpq    %r14, %r9
    jg      row_done_A

scalar_loop_A:
    cmpq    %r14, %r9
    jg      row_done_A

    # load scalars
    movsd   (%rbx,%r9,8), %xmm0
    addsd   -8(%rbx,%r9,8), %xmm0
    addsd   8(%rbx,%r9,8), %xmm0

    cmpq    $1, %r8
    je      no_up_A
    addsd   -%rax(%rbx,%r9,8), %xmm0
no_up_A:
    cmpq    %r14, %r8
    je      no_down_A
    addsd   %rax(%rbx,%r9,8), %xmm0
no_down_A:

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    jmp     scalar_loop_A

row_done_A:
    # restore r8 as i (we changed it with imul)
    leaq    1(%r15), %r8        # hack, better: keep separate counter
    # ---------- fixing: track i separately ----------
    # (will rewrite cleanly below)

    # Reset r8 to next i
    # In actual code we'd keep i in a separate reg, but for simplicity:
    movq    %r8, %r11           # save old i (actually not needed)

    # We messed up r8. For simplicity, recompute i from row pointer.
    # Better approach: we'll rewrite the whole loop cleanly below.
    # We'll reset i to 1 and reimplement the loop structure properly.
    jmp     row_done_A_clean

row_done_A_clean:
    # Not going to use this path. We'll reconstruct the loop.

    # ------------------------------------------------------------
    # Better implementation: keep i in r11.
    # We'll restructure the code from here.

    # Clean approach: 
    #   r11 = i
    #   rbx = A + i*n*8 + 8
    #   r12 = B + i*n*8 + 8
    #   r8 = row stride (n*8)
    #   r9 = j offset (0 = col1)

    # We'll rewrite the entire function cleanly below.
    # For now, jump to a clean implementation.

    jmp     clean_impl

# ============================================================
# Clean implementation (starting from scratch)
# ============================================================
clean_impl:
    # We'll redo the whole function with a clean structure:
    # r11 = i, r8 = row stride, r9 = j offset

    movq    %r13, %r8           # r8 = n
    shlq    $3, %r8             # r8 = n*8 (row stride)

    # tsteps loop
    movq    %rdi, %r15          # tsteps

t_loop:
    testq   %r15, %r15
    jz      done_clean

    # Step A->B
    movq    $1, %r11            # i
AB_loop:
    cmpq    %r14, %r11
    jg      AB_done

    # compute pointers
    movq    %rdx, %rbx
    movq    %r11, %rax
    imulq   %r8, %rax           # rax = i*row_stride
    addq    %rax, %rbx
    addq    $8, %rbx            # rbx = A + i*n*8 + 8

    movq    %rcx, %r12
    addq    %rax, %r12
    addq    $8, %r12            # r12 = B + i*n*8 + 8

    # vector part
    xorq    %r9, %r9
    movq    %r14, %r10
    subq    $8, %r10
    cmpq    %r10, %r9
    jg      AB_vec_done

AB_vec:
    vmovupd (%rbx,%r9,8), %ymm0
    vmovupd -8(%rbx,%r9,8), %ymm1
    vmovupd 8(%rbx,%r9,8), %ymm2

    cmpq    $1, %r11
    je      AB_no_up
    vmovupd -%r8(%rbx,%r9,8), %ymm3
    jmp     AB_got_up
AB_no_up:
    vmovupd %ymm0, %ymm3
AB_got_up:

    cmpq    %r14, %r11
    je      AB_no_down
    vmovupd %r8(%rbx,%r9,8), %ymm4
    jmp     AB_got_down
AB_no_down:
    vmovupd %ymm0, %ymm4
AB_got_down:

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd point_two(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r12,%r9,8)

    addq    $8, %r9
    cmpq    %r10, %r9
    jle     AB_vec

AB_vec_done:

    # scalar remainder
    cmpq    %r14, %r9
    jg      AB_row_done

AB_scalar:
    movsd   (%rbx,%r9,8), %xmm0
    addsd   -8(%rbx,%r9,8), %xmm0
    addsd   8(%rbx,%r9,8), %xmm0

    cmpq    $1, %r11
    je      AB_s_no_up
    addsd   -%r8(%rbx,%r9,8), %xmm0
AB_s_no_up:
    cmpq    %r14, %r11
    je      AB_s_no_down
    addsd   %r8(%rbx,%r9,8), %xmm0
AB_s_no_down:

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r14, %r9
    jle     AB_scalar

AB_row_done:
    incq    %r11
    cmpq    %r14, %r11
    jle     AB_loop

AB_done:
    decq    %r15
    jz      done_clean

    # Step B->A (mirror)
    movq    $1, %r11
BA_loop:
    cmpq    %r14, %r11
    jg      BA_done

    movq    %rcx, %rbx          # B as source
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %rax, %rbx
    addq    $8, %rbx

    movq    %rdx, %r12          # A as destination
    addq    %rax, %r12
    addq    $8, %r12

    xorq    %r9, %r9
    movq    %r14, %r10
    subq    $8, %r10
    cmpq    %r10, %r9
    jg      BA_vec_done

BA_vec:
    vmovupd (%rbx,%r9,8), %ymm0
    vmovupd -8(%rbx,%r9,8), %ymm1
    vmovupd 8(%rbx,%r9,8), %ymm2

    cmpq    $1, %r11
    je      BA_no_up
    vmovupd -%r8(%rbx,%r9,8), %ymm3
    jmp     BA_got_up
BA_no_up:
    vmovupd %ymm0, %ymm3
BA_got_up:

    cmpq    %r14, %r11
    je      BA_no_down
    vmovupd %r8(%rbx,%r9,8), %ymm4
    jmp     BA_got_down
BA_no_down:
    vmovupd %ymm0, %ymm4
BA_got_down:

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd point_two(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r12,%r9,8)

    addq    $8, %r9
    cmpq    %r10, %r9
    jle     BA_vec

BA_vec_done:

    cmpq    %r14, %r9
    jg      BA_row_done

BA_scalar:
    movsd   (%rbx,%r9,8), %xmm0
    addsd   -8(%rbx,%r9,8), %xmm0
    addsd   8(%rbx,%r9,8), %xmm0

    cmpq    $1, %r11
    je      BA_s_no_up
    addsd   -%r8(%rbx,%r9,8), %xmm0
BA_s_no_up:
    cmpq    %r14, %r11
    je      BA_s_no_down
    addsd   %r8(%rbx,%r9,8), %xmm0
BA_s_no_down:

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r14, %r9
    jle     BA_scalar

BA_row_done:
    incq    %r11
    cmpq    %r14, %r11
    jle     BA_loop

BA_done:
    decq    %r15
    jmp     t_loop

done_clean:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
