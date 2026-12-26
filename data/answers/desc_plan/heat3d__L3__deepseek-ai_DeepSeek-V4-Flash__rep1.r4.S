    .text
    .globl heat3d
    .type heat3d, @function

# heat3d(tsteps, n, A, B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # save arguments
    movq %rdi, %r12          # r12 = tsteps remaining
    movq %rsi, %rbx          # rbx = n
    movq %rdx, %r13          # r13 = A base
    movq %rcx, %r14          # r14 = B base

    # n-2 = interior dimension
    leaq -2(%rbx), %r15      # r15 = n-2
    cmpq $0, %r15
    jle .Ldone               # n <= 2 => no interior

    # strides in bytes
    leaq (%rbx,%rbx,8), %r8  # r8 = 8*n   (j-stride)
    movq %r8, %r9
    imulq %rbx, %r9          # r9 = 8*n*n (i-stride)

    # constant 0.125 in ymm10, 6.0 in ymm11
    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm10
    vpbroadcastq %xmm10, %ymm10

    movq $6, %rax
    vmovq %rax, %xmm11
    vpbroadcastq %xmm11, %ymm11

    # compute start offset for interior (1,1,1) in bytes
    movq %rbx, %rax
    imulq %rbx, %rax         # n^2
    addq %rbx, %rax          # n^2 + n
    incq %rax                # n^2 + n + 1
    shlq $3, %rax            # *8 bytes

    addq %r13, %rax          # A + interior_start
    movq %rax, %r15          # r15 = A_interior_start

    .Louter:
        # ---- Sweep A -> B ----
        # rsi = A_interior_start, rdi = B_interior_start
        movq %r15, %rsi
        movq %r14, %rdi
        addq %rax, %rdi       # B_interior_start

        # i loop: i from 1 to n-2
        movq $1, %r10
        .Li_AB:
            # j loop: j from 1 to n-2
            movq $1, %r11
            .Lj_AB:
                # compute base pointers for (i,j)
                # A_base = A_interior_start + (i-1)*r9 + (j-1)*r8
                # B_base = B_interior_start + (i-1)*r9 + (j-1)*r8
                movq %rsi, %rdx
                movq %r10, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rdx
                movq %r11, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rdx   # rdx = A[i,j,1]

                movq %rdi, %rcx
                movq %r10, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rcx
                movq %r11, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rcx   # rcx = B[i,j,1]

                # k loop: k from 1 to n-2
                movq $1, %r9
                .Lk_AB:
                    # check if k > n-2
                    movq %rbx, %rax
                    subq $2, %rax
                    cmpq %rax, %r9
                    jg .Lnext_j_AB

                    # vectorized? check if at least 4 elements left (k+3 <= n-1)
                    movq %r9, %rax
                    addq $3, %rax
                    movq %rbx, %rdi
                    decq %rdi           # rdi = n-1
                    cmpq %rdi, %rax
                    jg .Lscalar_AB

                    # vector processing
                    movq %r9, %rax
                    shlq $3, %rax       # k*8
                    # load center 4 elements
                    vmovupd (%rdx,%rax), %ymm0       # A[k..k+3]
                    # load k-1
                    vmovupd -8(%rdx,%rax), %ymm1
                    # load k+1
                    vmovupd 8(%rdx,%rax), %ymm2

                    # i-1 neighbors
                    movq %rax, %rbx
                    subq %r8, %rbx      # (i-1) offset relative to i
                    vmovupd (%rdx,%rbx), %ymm3
                    # i+1 neighbors
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm4
                    # j-1 neighbors
                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm5
                    # j+1 neighbors
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm6

                    # sum neighbors
                    vaddpd %ymm1, %ymm2, %ymm7
                    vaddpd %ymm3, %ymm7, %ymm7
                    vaddpd %ymm4, %ymm7, %ymm7
                    vaddpd %ymm5, %ymm7, %ymm7
                    vaddpd %ymm6, %ymm7, %ymm7

                    # sum - 6*center
                    vmulpd %ymm0, %ymm11, %ymm8
                    vsubpd %ymm8, %ymm7, %ymm7
                    # *0.125
                    vmulpd %ymm10, %ymm7, %ymm7
                    # + center
                    vaddpd %ymm0, %ymm7, %ymm7

                    vmovupd %ymm7, (%rcx,%rax)

                    addq $4, %r9
                    jmp .Lk_AB

                .Lscalar_AB:
                    movq %r9, %rax
                    shlq $3, %rax       # k*8
                    vmovsd (%rdx,%rax), %xmm0       # center
                    vmovsd -8(%rdx,%rax), %xmm1     # k-1
                    vmovsd 8(%rdx,%rax), %xmm2      # k+1

                    # i-1
                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm3
                    # i+1
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm4
                    # j-1
                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm5
                    # j+1
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm6

                    vaddsd %xmm1, %xmm2, %xmm7
                    vaddsd %xmm3, %xmm7, %xmm7
                    vaddsd %xmm4, %xmm7, %xmm7
                    vaddsd %xmm5, %xmm7, %xmm7
                    vaddsd %xmm6, %xmm7, %xmm7

                    movsd %xmm0, %xmm8
                    mulsd %xmm11, %xmm8
                    subsd %xmm8, %xmm7
                    mulsd %xmm10, %xmm7
                    addsd %xmm0, %xmm7

                    vmovsd %xmm7, (%rcx,%rax)

                    incq %r9
                    jmp .Lk_AB

            .Lnext_j_AB:
                incq %r11
                cmpq %rbx, %r11
                jl .Lj_AB
        .Lnext_i_AB:
            incq %r10
            cmpq %rbx, %r10
            jl .Li_AB

        # ---- Sweep B -> A ----
        # now source = B, dest = A
        movq %r15, %rdi       # now rdi = A_interior_start (dest)
        movq %r14, %rsi
        addq %rax, %rsi       # rsi = B_interior_start (source)
        # Actually we already have rax = interior_start offset

        # i loop
        movq $1, %r10
        .Li_BA:
            # j loop
            movq $1, %r11
            .Lj_BA:
                # compute base pointers for (i,j)
                # B_base = rsi + (i-1)*r9 + (j-1)*r8
                # A_base = rdi + (i-1)*r9 + (j-1)*r8
                movq %rsi, %rdx
                movq %r10, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rdx
                movq %r11, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rdx   # rdx = B[i,j,1]

                movq %rdi, %rcx
                movq %r10, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rcx
                movq %r11, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rcx   # rcx = A[i,j,1]

                # k loop
                movq $1, %r9
                .Lk_BA:
                    # check if k > n-2
                    movq %rbx, %rax
                    subq $2, %rax
                    cmpq %rax, %r9
                    jg .Lnext_j_BA

                    # vectorized? check if at least 4 elements left
                    movq %r9, %rax
                    addq $3, %rax
                    movq %rbx, %rdi
                    decq %rdi
                    cmpq %rdi, %rax
                    jg .Lscalar_BA

                    movq %r9, %rax
                    shlq $3, %rax       # k*8
                    vmovupd (%rdx,%rax), %ymm0       # B[k..k+3]
                    vmovupd -8(%rdx,%rax), %ymm1
                    vmovupd 8(%rdx,%rax), %ymm2

                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm3
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm4
                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm5
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovupd (%rdx,%rbx), %ymm6

                    vaddpd %ymm1, %ymm2, %ymm7
                    vaddpd %ymm3, %ymm7, %ymm7
                    vaddpd %ymm4, %ymm7, %ymm7
                    vaddpd %ymm5, %ymm7, %ymm7
                    vaddpd %ymm6, %ymm7, %ymm7

                    vmulpd %ymm0, %ymm11, %ymm8
                    vsubpd %ymm8, %ymm7, %ymm7
                    vmulpd %ymm10, %ymm7, %ymm7
                    vaddpd %ymm0, %ymm7, %ymm7

                    vmovupd %ymm7, (%rcx,%rax)

                    addq $4, %r9
                    jmp .Lk_BA

                .Lscalar_BA:
                    movq %r9, %rax
                    shlq $3, %rax       # k*8
                    vmovsd (%rdx,%rax), %xmm0
                    vmovsd -8(%rdx,%rax), %xmm1
                    vmovsd 8(%rdx,%rax), %xmm2

                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm3
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm4
                    movq %rax, %rbx
                    subq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm5
                    addq %r8, %rbx
                    addq %r8, %rbx
                    vmovsd (%rdx,%rbx), %xmm6

                    vaddsd %xmm1, %xmm2, %xmm7
                    vaddsd %xmm3, %xmm7, %xmm7
                    vaddsd %xmm4, %xmm7, %xmm7
                    vaddsd %xmm5, %xmm7, %xmm7
                    vaddsd %xmm6, %xmm7, %xmm7

                    movsd %xmm0, %xmm8
                    mulsd %xmm11, %xmm8
                    subsd %xmm8, %xmm7
                    mulsd %xmm10, %xmm7
                    addsd %xmm0, %xmm7

                    vmovsd %xmm7, (%rcx,%rax)

                    incq %r9
                    jmp .Lk_BA

            .Lnext_j_BA:
                incq %r11
                cmpq %rbx, %r11
                jl .Lj_BA
        .Lnext_i_BA:
            incq %r10
            cmpq %rbx, %r10
            jl .Li_BA

        decq %r12
        jg .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size heat3d, .-heat3d
