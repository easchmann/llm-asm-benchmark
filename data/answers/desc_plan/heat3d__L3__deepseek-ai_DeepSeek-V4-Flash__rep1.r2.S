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

    movq %rdi, %r12          # r12 = remaining tsteps
    movq %rsi, %rbx          # rbx = n
    movq %rdx, %r13          # r13 = A base
    movq %rcx, %r14          # r14 = B base

    # compute n-2 in r15 (interior size per dimension)
    leaq -2(%rbx), %r15      # r15 = n-2
    cmpq $0, %r15
    jle .Ldone               # if n <= 2, no interior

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

    # compute start offset for interior (1,1,1)
    movq %rbx, %rax
    incq %rax                # n+1
    imulq %rbx, %rax         # n*(n+1)
    addq %rax, %rax          # 2*n*(n+1)  -> actually n*n + n
    # better: (1*n + 1)*n + 1 = n*n + n + 1
    # recompute
    movq %rbx, %rax
    imulq %rbx, %rax         # n^2
    addq %rbx, %rax          # n^2 + n
    incq %rax                # n^2 + n + 1
    shlq $3, %rax            # *8 bytes

    addq %r13, %rax          # A + interior start
    movq %rax, %r15          # r15 = A_interior_start

    movq %r14, %rcx
    addq %rax, %rcx          # rcx = B_interior_start (not saved yet)

    .Louter:
        # ---- Sweep A -> B ----
        # reset pointers
        movq %r15, %rdx       # rdx = A_interior_start
        movq %r14, %rcx
        addq %r15, %rcx
        subq %r13, %rcx       # rcx = B_interior_start = r14 + (A_interior_start - A)
        # simpler: compute B_interior_start = r14 + (r15 - r13)
        movq %r15, %rdx
        subq %r13, %rdx       # offset = interior_start - A_base
        movq %r14, %rcx
        addq %rdx, %rcx       # B_interior_start

        movq %r15, %rdx       # rdx = A_interior_start

        # i loop
        movq $1, %r11
        .Li_AB:
            # j loop
            movq $1, %r10
            .Lj_AB:
                # k loop
                movq $1, %r9
                .Lk_AB:
                    # check if >= 4 left in k
                    leaq -1(%rbx), %rax
                    cmpq %rax, %r9
                    jge .Lscalar_AB
                    leaq 3(%r9), %rax
                    cmpq %r15, %rax   # wrong compare, use n-2
                    # fix: compare against n-2
                    leaq -2(%rbx), %rax
                    cmpq %rax, %r9
                    jg .Lscalar_AB

                    # vector load center
                    movq %r9, %rax
                    decq %rax          # k-1
                    shlq $3, %rax
                    vmovupd (%rdx,%rax), %ymm0       # A[k]
                    vmovupd -8(%rdx,%rax), %ymm1     # A[k-1]
                    vmovupd 8(%rdx,%rax), %ymm2      # A[k+1]

                    # i-1 / i+1
                    vmovupd -0(%rdx,%rax)-%r9? # not valid AT&T
                    # Better compute base for this k
                    movq %r9, %rdi
                    decq %rdi
                    shlq $3, %rdi      # (k-1)*8
                    vmovupd (%rdx,%rdi), %ymm0
                    vmovupd -8(%rdx,%rdi), %ymm1
                    vmovupd 8(%rdx,%rdi), %ymm2

                    subq %r9, %rdi
                    addq %r9, %rdi
                    # We'll just use rdi for all offsets

                    # i-1: -r9 (i-stride)
                    movq %rdi, %rax
                    subq %r9, %rax
                    vmovupd (%rdx,%rax), %ymm3
                    # i+1: +r9
                    movq %rdi, %rax
                    addq %r9, %rax
                    vmovupd (%rdx,%rax), %ymm4
                    # j-1: -r8
                    movq %rdi, %rax
                    subq %r8, %rax
                    vmovupd (%rdx,%rax), %ymm5
                    # j+1: +r8
                    movq %rdi, %rax
                    addq %r8, %rax
                    vmovupd (%rdx,%rax), %ymm6

                    # sum = (ymm1+ymm2) + (ymm3+ymm4) + (ymm5+ymm6)
                    vaddpd %ymm1, %ymm2, %ymm7
                    vaddpd %ymm3, %ymm7, %ymm7
                    vaddpd %ymm4, %ymm7, %ymm7
                    vaddpd %ymm5, %ymm7, %ymm7
                    vaddpd %ymm6, %ymm7, %ymm7
                    # sum -= 6*center
                    vmulpd %ymm0, %ymm11, %ymm12
                    vsubpd %ymm12, %ymm7, %ymm7
                    # sum *= 0.125
                    vmulpd %ymm10, %ymm7, %ymm7
                    # B = A + sum
                    vaddpd %ymm0, %ymm7, %ymm7

                    # store to B at same k-offset in rcx
                    vmovupd %ymm7, (%rcx,%rdi)

                    addq $4, %r9
                    jmp .Lk_AB

                .Lscalar_AB:
                    cmpq %rbx, %r9
                    jge .Lnext_j_AB
                    leaq -1(%rbx), %rax
                    cmpq %rax, %r9
                    jge .Lnext_j_AB

                    movq %r9, %rdi
                    decq %rdi
                    shlq $3, %rdi
                    movsd (%rdx,%rdi), %xmm0
                    movsd -8(%rdx,%rdi), %xmm1
                    movsd 8(%rdx,%rdi), %xmm2

                    movq %rdi, %rax
                    subq %r9, %rax
                    movsd (%rdx,%rax), %xmm3
                    movq %rdi, %rax
                    addq %r9, %rax
                    movsd (%rdx,%rax), %xmm4
                    movq %rdi, %rax
                    subq %r8, %rax
                    movsd (%rdx,%rax), %xmm5
                    movq %rdi, %rax
                    addq %r8, %rax
                    movsd (%rdx,%rax), %xmm6

                    vaddsd %xmm1, %xmm2, %xmm7
                    vaddsd %xmm3, %xmm7, %xmm7
                    vaddsd %xmm4, %xmm7, %xmm7
                    vaddsd %xmm5, %xmm7, %xmm7
                    vaddsd %xmm6, %xmm7, %xmm7

                    movsd %xmm0, %xmm8
                    mulsd %xmm11, %xmm8   # 6*center
                    subsd %xmm8, %xmm7
                    mulsd %xmm10, %xmm7
                    addsd %xmm0, %xmm7
                    movsd %xmm7, (%rcx,%rdi)

                    incq %r9
                    jmp .Lscalar_AB

            .Lnext_j_AB:
                incq %r10
                cmpq %rbx, %r10
                jl .Lj_AB
        .Lnext_i_AB:
            incq %r11
            cmpq %rbx, %r11
            jl .Li_AB

        # ---- Sweep B -> A ----
        # swap pointers: source = B_interior, dest = A_interior
        movq %r15, %rdx
        subq %r13, %rdx
        movq %r14, %rcx
        addq %rdx, %rcx   # rcx = B_interior_start
        movq %r15, %rdx   # rdx = A_interior_start

        # swap: now source = B, dest = A
        movq %rcx, %rsi
        movq %rdx, %rcx
        movq %rsi, %rdx

        # i loop
        movq $1, %r11
        .Li_BA:
            movq $1, %r10
            .Lj_BA:
                movq $1, %r9
                .Lk_BA:
                    leaq -2(%rbx), %rax
                    cmpq %rax, %r9
                    jg .Lscalar_BA

                    # vector
                    movq %r9, %rdi
                    decq %rdi
                    shlq $3, %rdi
                    vmovupd (%rdx,%rdi), %ymm0
                    vmovupd -8(%rdx,%rdi), %ymm1
                    vmovupd 8(%rdx,%rdi), %ymm2

                    movq %rdi, %rax
                    subq %r9, %rax
                    vmovupd (%rdx,%rax), %ymm3
                    movq %rdi, %rax
                    addq %r9, %rax
                    vmovupd (%rdx,%rax), %ymm4
                    movq %rdi, %rax
                    subq %r8, %rax
                    vmovupd (%rdx,%rax), %ymm5
                    movq %rdi, %rax
                    addq %r8, %rax
                    vmovupd (%rdx,%rax), %ymm6

                    vaddpd %ymm1, %ymm2, %ymm7
                    vaddpd %ymm3, %ymm7, %ymm7
                    vaddpd %ymm4, %ymm7, %ymm7
                    vaddpd %ymm5, %ymm7, %ymm7
                    vaddpd %ymm6, %ymm7, %ymm7

                    vmulpd %ymm0, %ymm11, %ymm12
                    vsubpd %ymm12, %ymm7, %ymm7
                    vmulpd %ymm10, %ymm7, %ymm7
                    vaddpd %ymm0, %ymm7, %ymm7

                    vmovupd %ymm7, (%rcx,%rdi)

                    addq $4, %r9
                    jmp .Lk_BA

                .Lscalar_BA:
                    cmpq %rbx, %r9
                    jge .Lnext_j_BA
                    leaq -1(%rbx), %rax
                    cmpq %rax, %r9
                    jge .Lnext_j_BA

                    movq %r9, %rdi
                    decq %rdi
                    shlq $3, %rdi
                    movsd (%rdx,%rdi), %xmm0
                    movsd -8(%rdx,%rdi), %xmm1
                    movsd 8(%rdx,%rdi), %xmm2

                    movq %rdi, %rax
                    subq %r9, %rax
                    movsd (%rdx,%rax), %xmm3
                    movq %rdi, %rax
                    addq %r9, %rax
                    movsd (%rdx,%rax), %xmm4
                    movq %rdi, %rax
                    subq %r8, %rax
                    movsd (%rdx,%rax), %xmm5
                    movq %rdi, %rax
                    addq %r8, %rax
                    movsd (%rdx,%rax), %xmm6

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
                    movsd %xmm7, (%rcx,%rdi)

                    incq %r9
                    jmp .Lscalar_BA

            .Lnext_j_BA:
                incq %r10
                cmpq %rbx, %r10
                jl .Lj_BA
        .Lnext_i_BA:
            incq %r11
            cmpq %rbx, %r11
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
