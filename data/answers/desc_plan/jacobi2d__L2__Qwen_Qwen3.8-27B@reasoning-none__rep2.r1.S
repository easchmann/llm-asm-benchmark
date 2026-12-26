    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
.Lconst_02:
    .double 0.2

    .text
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %rbx    # A base
    movq    %rcx, %r12    # B base

    # stride = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r15    # r15 = stride = n*8

    # inner count = n - 2
    leaq    -2(%r13), %r11   # r11 = n-2 (interior dimension)

    testq   %r14, %r14
    je      .Lend

    # Load 0.2
    vmovsd  .Lconst_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.Lstep_loop:
    # ---- Sub-step 1: B[i][j] from A ----
    # i from 1 to n-2
    movq    $1, %r8        # r8 = i

    # Initialize row pointers for i=1
    # row_center = A + 1*stride
    leaq    (%rbx, %r15), %r9      # r9 = A[i][0], i=1
    leaq    -%r15(%r9), %r10       # r10 = A[i-1][0]
    leaq    %r15(%r9), %rcx        # rcx = A[i+1][0]
    leaq    (%r12, %r15), %rdx     # rdx = B[i][0], i=1

    .Ls1_row:
        # j loop
        movq    $1, %rax    # rax = j

        # Vector part: while rax <= n-5 (i.e., rax+3 <= n-2)
        leaq    -5(%r13), %rdi   # rdi = n-5
        cmpq    %rax, %rdi
        ja      .Ls1_scalar

        .Ls1_vec:
            # offset = rax * 8
            movq    %rax, %rsi
            shlq    $3, %rsi

            # Load 5 terms (4-wide)
            vmovupd (%r9, %rsi), %ymm1      # center: A[i][j..j+3]
            vmovupd -8(%r9, %rsi), %ymm2    # left: A[i][j-1..j+2]
            vmovupd 8(%r9, %rsi), %ymm3     # right: A[i][j+1..j+4]
            vmovupd (%r10, %rsi), %ymm4     # up: A[i-1][j..j+3]
            vmovupd (%rcx, %rsi), %ymm5     # down: A[i+1][j..j+3]

            vaddpd  %ymm2, %ymm1, %ymm1
            vaddpd  %ymm3, %ymm1, %ymm1
            vaddpd  %ymm4, %ymm1, %ymm1
            vaddpd  %ymm5, %ymm1, %ymm1
            vmulpd  %ymm0, %ymm1, %ymm1

            vmovupd %ymm1, (%rdx, %rsi)

            addq    $4, %rax
            cmpq    %rax, %rdi
            jbe     .Ls1_vec

            # After vector loop, rax = last_j + 4, where last_j was the last full chunk start
            # Now handle scalar remainder: while rax <= n-2
            .Ls1_scalar:
                cmpq    %r11, %rax
                ja      .Ls1_row_done

                .Ls1_scalar_inner:
                    movq    %rax, %rsi
                    shlq    $3, %rsi

                    movsd   (%r9, %rsi), %xmm2
                    movsd   -8(%r9, %rsi), %xmm3
                    movsd   8(%r9, %rsi), %xmm4
                    movsd   (%r10, %rsi), %xmm5
                    movsd   (%rcx, %rsi), %xmm6

                    addsd   %xmm3, %xmm2
                    addsd   %xmm4, %xmm2
                    addsd   %xmm5, %xmm2
                    addsd   %xmm6, %xmm2
                    mulsd   %xmm0, %xmm2

                    movsd   %xmm2, (%rdx, %rsi)

                    addq    $1, %rax
                    cmpq    %r11, %rax
                    jbe     .Ls1_scalar_inner
                .Ls1_row_done:

        # Advance to next row
        leaq    %r15(%r9), %r9
        leaq    %r15(%r10), %r10
        leaq    %r15(%rcx), %rcx
        leaq    %r15(%rdx), %rdx
        addq    $1, %r8
        cmpq    %r11, %r8
        jbe     .Ls1_row

    # ---- Sub-step 2: A[i][j] from B ----
    movq    $1, %r8

    # Initialize row pointers for i=1
    leaq    (%r12, %r15), %r9      # r9 = B[i][0], i=1
    leaq    -%r15(%r9), %r10       # r10 = B[i-1][0]
    leaq    %r15(%r9), %rcx        # rcx = B[i+1][0]
    leaq    (%rbx, %r15), %rdx     # rdx = A[i][0], i=1

    .Ls2_row:
        movq    $1, %rax

        leaq    -5(%r13), %rdi   # n-5
        cmpq    %rax, %rdi
        ja      .Ls2_scalar

        .Ls2_vec:
            movq    %rax, %rsi
            shlq    $3, %rsi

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

            addq    $4, %rax
            cmpq    %rax, %rdi
            jbe     .Ls2_vec

            .Ls2_scalar:
                cmpq    %r11, %rax
                ja      .Ls2_row_done

                .Ls2_scalar_inner:
                    movq    %rax, %rsi
                    shlq    $3, %rsi

                    movsd   (%r9, %rsi), %xmm2
                    movsd   -8(%r9, %rsi), %xmm3
                    movsd   8(%r9, %rsi), %xmm4
                    movsd   (%r10, %rsi), %xmm5
                    movsd   (%rcx, %rsi), %xmm6

                    addsd   %xmm3, %xmm2
                    addsd   %xmm4, %xmm2
                    addsd   %xmm5, %xmm2
                    addsd   %xmm6, %xmm2
                    mulsd   %xmm0, %xmm2

                    movsd   %xmm2, (%rdx, %rsi)

                    addq    $1, %rax
                    cmpq    %r11, %rax
                    jbe     .Ls2_scalar_inner
                .Ls2_row_done:

        leaq    %r15(%r9), %r9
        leaq    %r15(%r10), %r10
        leaq    %r15(%rcx), %rcx
        leaq    %r15(%rdx), %rdx
        addq    $1, %r8
        cmpq    %r11, %r8
        jbe     .Ls2_row

    decq    %r14
    jne     .Lstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
