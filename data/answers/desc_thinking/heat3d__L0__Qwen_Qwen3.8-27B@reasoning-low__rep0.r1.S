    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Setup: r12=tsteps, r13=n, r15=A, rbx=B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r15
    movq    %rcx, %rbx

    # Byte strides: r14 = n*8, r10 = n*n*8
    movq    %r13, %r14
    shlq    $3, %r14
    movq    %r13, %r10
    imulq   %r14, %r10

    # Constants: ymm8 = 0.25, ymm9 = 0.125 (broadcast)
    movsd   .LC0(%rip), %xmm8
    vpbroadcastq %xmm8, %ymm8
    movsd   .LC1(%rip), %xmm9
    vpbroadcastq %xmm9, %ymm9

    .L_t_loop:
    # ===================== Pass 1: A -> B =====================
    movq    %r13, %rsi
    subq    $2, %rsi            # rsi = n-2 (i iterations remaining)
    movq    $1, %r8
    .L_i1:
        movq    %r13, %rdi
        subq    $2, %rdi        # rdi = n-2 (j iterations remaining)
        movq    $1, %r9
        .L_j1:
            # row_offset = i * n2_bytes + j * n_bytes
            movq    %r8, %rax
            imulq   %r10, %rax
            movq    %r9, %rdx
            imulq   %r14, %rdx
            addq    %rax, %rdx      # rdx = row_offset (bytes)

            leaq    8(%r15, %rdx, 1), %rcx   # rcx = src (A + row + 8)
            leaq    8(%rbx, %rdx, 1), %rax   # rax = dst (B + row + 8)

            # Vectorized k-loop: (n-2)/4 groups
            movq    %r13, %rdx
            subq    $2, %rdx
            shrq    $2, %rdx
            .L_vk1:
                vmovupd -8(%rcx), %ymm0             # k-1
                vmovupd (%rcx), %ymm1                # center
                vmovupd 8(%rcx), %ymm2               # k+1
                vmovupd (%rcx, %r10, 1), %ymm3       # i+1
                movq    %rcx, %r11
                subq    %r10, %r11
                vmovupd (%r11), %ymm4                # i-1
                vmovupd (%rcx, %r14, 1), %ymm5       # j+1
                movq    %rcx, %rbp
                subq    %r14, %rbp
                vmovupd (%rbp), %ymm6                # j-1

                vaddpd  %ymm3, %ymm0, %ymm10
                vaddpd  %ymm4, %ymm2, %ymm11
                vaddpd  %ymm6, %ymm5, %ymm12
                vaddpd  %ymm11, %ymm10, %ymm10
                vaddpd  %ymm12, %ymm10, %ymm10
                vmulpd  %ymm9, %ymm10, %ymm10
                vmulpd  %ymm8, %ymm1, %ymm1
                vaddpd  %ymm1, %ymm10, %ymm10

                vmovupd %ymm10, (%rax)

                addq    $32, %rcx
                addq    $32, %rax
                decq    %rdx
                jnz     .L_vk1

            # Scalar remainder: (n-2) % 4 elements
            movq    %r13, %rdx
            subq    $2, %rdx
            andq    $3, %rdx
            .L_sk1:
                movsd   -8(%rcx), %xmm0
                movsd   8(%rcx), %xmm2
                leaq    (%rcx, %r10, 1), %r11
                movsd   (%r11), %xmm3
                leaq    (%rcx, %r14, 1), %rbp
                movsd   (%rbp), %xmm5
                movq    %rcx, %r11
                subq    %r10, %r11
                movsd   (%r11), %xmm4
                movq    %rcx, %rbp
                subq    %r14, %rbp
                movsd   (%rbp), %xmm6
                movsd   (%rcx), %xmm1

                addsd   %xmm3, %xmm0
                addsd   %xmm2, %xmm0
                addsd   %xmm4, %xmm0
                addsd   %xmm5, %xmm0
                addsd   %xmm6, %xmm0
                mulsd   %xmm9, %xmm0
                mulsd   %xmm8, %xmm1
                addsd   %xmm1, %xmm0

                movsd   %xmm0, (%rax)

                addq    $8, %rcx
                addq    $8, %rax
                decq    %rdx
                jnz     .L_sk1

            incq    %r9
            decq    %rdi
            jnz     .L_j1
        incq    %r8
        decq    %rsi
        jnz     .L_i1

    # ===================== Pass 2: B -> A =====================
    movq    %r13, %rsi
    subq    $2, %rsi
    movq    $1, %r8
    .L_i2:
        movq    %r13, %rdi
        subq    $2, %rdi
        movq    $1, %r9
        .L_j2:
            movq    %r8, %rax
            imulq   %r10, %rax
            movq    %r9, %rdx
            imulq   %r14, %rdx
            addq    %rax, %rdx

            leaq    8(%rbx, %rdx, 1), %rcx   # src = B
            leaq    8(%r15, %rdx, 1), %rax   # dst = A

            movq    %r13, %rdx
            subq    $2, %rdx
            shrq    $2, %rdx
            .L_vk2:
                vmovupd -8(%rcx), %ymm0
                vmovupd (%rcx), %ymm1
                vmovupd 8(%rcx), %ymm2
                vmovupd (%rcx, %r10, 1), %ymm3
                movq    %rcx, %r11
                subq    %r10, %r11
                vmovupd (%r11), %ymm4
                vmovupd (%rcx, %r14, 1), %ymm5
                movq    %rcx, %rbp
                subq    %r14, %rbp
                vmovupd (%rbp), %ymm6

                vaddpd  %ymm3, %ymm0, %ymm10
                vaddpd  %ymm4, %ymm2, %ymm11
                vaddpd  %ymm6, %ymm5, %ymm12
                vaddpd  %ymm11, %ymm10, %ymm10
                vaddpd  %ymm12, %ymm10, %ymm10
                vmulpd  %ymm9, %ymm10, %ymm10
                vmulpd  %ymm8, %ymm1, %ymm1
                vaddpd  %ymm1, %ymm10, %ymm10

                vmovupd %ymm10, (%rax)

                addq    $32, %rcx
                addq    $32, %rax
                decq    %rdx
                jnz     .L_vk2

            movq    %r13, %rdx
            subq    $2, %rdx
            andq    $3, %rdx
            .L_sk2:
                movsd   -8(%rcx), %xmm0
                movsd   8(%rcx), %xmm2
                leaq    (%rcx, %r10, 1), %r11
                movsd   (%r11), %xmm3
                leaq    (%rcx, %r14, 1), %rbp
                movsd   (%rbp), %xmm5
                movq    %rcx, %r11
                subq    %r10, %r11
                movsd   (%r11), %xmm4
                movq    %rcx, %rbp
                subq    %r14, %rbp
                movsd   (%rbp), %xmm6
                movsd   (%rcx), %xmm1

                addsd   %xmm3, %xmm0
                addsd   %xmm2, %xmm0
                addsd   %xmm4, %xmm0
                addsd   %xmm5, %xmm0
                addsd   %xmm6, %xmm0
                mulsd   %xmm9, %xmm0
                mulsd   %xmm8, %xmm1
                addsd   %xmm1, %xmm0

                movsd   %xmm0, (%rax)

                addq    $8, %rcx
                addq    $8, %rax
                decq    %rdx
                jnz     .L_sk2

            incq    %r9
            decq    %rdi
            jnz     .L_j2
        incq    %r8
        decq    %rsi
        jnz     .L_i2

    decq    %r12
    jnz     .L_t_loop

    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.25
.LC1:
    .double 0.125
