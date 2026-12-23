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
    imulq %rbx, %rax         # n^2
    addq %rbx, %rax          # n^2 + n
    incq %rax                # n^2 + n + 1
    shlq $3, %rax            # *8 bytes

    addq %r13, %rax          # A + interior start
    movq %rax, %r15          # r15 = A_interior_start

    .Louter:
        # ---- Sweep A -> B ----
        # reset pointers
        movq %r15, %rdx       # rdx = A_interior_start
        movq %r14, %rcx
        subq %r13, %rax       # rax = interior_start - A_base
        addq %rax, %rcx       # rcx = B_interior_start

        # Save pointers for this sweep
        movq %rdx, %rsi       # rsi = A_interior_start (source)
        movq %rcx, %rdi       # rdi = B_interior_start (dest)

        # i loop
        movq $1, %r11
        .Li_AB:
            # j loop
            movq $1, %r10
            .Lj_AB:
                # compute base pointer for this (i,j)
                # base = source + (r11-1)*r9 + (r10-1)*r8 + (1-1)*8
                #      = source + (i-1)*r9 + (j-1)*r8
                movq %rsi, %rdx
                movq %r11, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rdx
                movq %r10, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rdx   # rdx points to A[i,j,1]
                
                movq %rdi, %rcx
                movq %r11, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rcx
                movq %r10, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rcx   # rcx points to B[i,j,1]

                # k loop
                movq $1, %r9
                .Lk_AB:
                    leaq -2(%rbx), %rax
                    cmpq %rax, %r9
                    jg .Lnext_j_AB   # k > n-2, done with this j

                    # check if we can do vector processing (at least 4 elements left)
                    movq %r9, %rax
                    addq $3, %rax
                    leaq -1(%rbx), %rdi    # n-1
                    cmpq %rdi, %rax
                    jle .Lvector_AB

                    # scalar processing
                    .Lscalar_AB:
                        # compute offset for k
                        movq %r9, %rax
                        shlq $3, %rax       # k*8
                        # load center
                        vmovsd (%rdx,%rax), %xmm0
                        vmovsd -8(%rdx,%rax), %xmm1   # k-1
                        vmovsd 8(%rdx,%rax), %xmm2    # k+1
                        # i-1
                        vmovsd -0(%rdx,%rax), %xmm3
                        subq %r9, %rax
                        vmovsd (%rdx,%rax), %xmm3
                        addq %r9, %rax
                        # i+1
                        addq %r9, %rax
                        vmovsd (%rdx,%rax), %xmm4
                        subq %r9, %rax
                        # j-1
                        subq %r8, %rax
                        vmovsd (%rdx,%rax), %xmm5
                        addq %r8, %rax
                        # j+1
                        addq %r8, %rax
                        vmovsd (%rdx,%rax), %xmm6
                        subq %r8, %rax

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
                        
                        # store to B
                        movq %r9, %rax
                        shlq $3, %rax
                        vmovsd %xmm7, (%rcx,%rax)

                        incq %r9
                        jmp .Lk_AB

                    .Lvector_AB:
                        # vector processing - process 4 elements
                        movq %r9, %rax
                        shlq $3, %rax       # k*8
                        vmovupd (%rdx,%rax), %ymm0       # A[k,k+1,k+2,k+3]
                        vmovupd -8(%rdx,%rax), %ymm1     # A[k-1..k+2]
                        vmovupd 8(%rdx,%rax), %ymm2      # A[k+1..k+4]
                        
                        # i-1 neighbors
                        movq %rax, %rdi
                        subq %r9, %rdi
                        vmovupd (%rdx,%rdi), %ymm3
                        # i+1 neighbors
                        addq %r9, %rdi
                        addq %r9, %rdi
                        vmovupd (%rdx,%rdi), %ymm4
                        # j-1 neighbors
                        subq %r8, %rdi
                        vmovupd (%rdx,%rdi), %ymm5
                        # j+1 neighbors
                        addq %r8, %rdi
                        addq %r8, %rdi
                        vmovupd (%rdx,%rdi), %ymm6

                        vaddpd %ymm1, %ymm2, %ymm7
                        vaddpd %ymm3, %ymm7, %ymm7
                        vaddpd %ymm4, %ymm7, %ymm7
                        vaddpd %ymm5, %ymm7, %ymm7
                        vaddpd %ymm6, %ymm7, %ymm7

                        vmulpd %ymm0, %ymm11, %ymm12
                        vsubpd %ymm12, %ymm7, %ymm7
                        vmulpd %ymm10, %ymm7, %ymm7
                        vaddpd %ymm0, %ymm7, %ymm7

                        vmovupd %ymm7, (%rcx,%rax)

                        addq $4, %r9
                        jmp .Lk_AB

            .Lnext_j_AB:
                incq %r10
                cmpq %rbx, %r10
                jl .Lj_AB
        .Lnext_i_AB:
            incq %r11
            cmpq %rbx, %r11
            jl .Li_AB

        # ---- Sweep B -> A ----
        # swap pointers: source = B, dest = A
        movq %rsi, %rdx       # rdx = A_interior_start
        movq %rdi, %rcx       # rcx = B_interior_start
        # now source = B, dest = A
        xchgq %rdx, %rdi
        xchgq %rcx, %rsi
        movq %rdi, %rdx       # rdx = B_interior_start (source)
        movq %rsi, %rcx       # rcx = A_interior_start (dest)

        # i loop
        movq $1, %r11
        .Li_BA:
            # j loop
            movq $1, %r10
            .Lj_BA:
                # compute base pointer for this (i,j)
                movq %rdx, %rsi
                movq %r11, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rsi
                movq %r10, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rsi   # rsi points to B[i,j,1]
                
                movq %rcx, %rdi
                movq %r11, %rax
                decq %rax
                imulq %r9, %rax
                addq %rax, %rdi
                movq %r10, %rax
                decq %rax
                imulq %r8, %rax
                addq %rax, %rdi   # rdi points to A[i,j,1]

                # k loop
                movq $1, %r9
                .Lk_BA:
                    leaq -2(%rbx), %rax
                    cmpq %rax, %r9
                    jg .Lnext_j_BA

                    movq %r9, %rax
                    addq $3, %rax
                    leaq -1(%rbx), %rcx
                    cmpq %rcx, %rax
                    jle .Lvector_BA

                    .Lscalar_BA:
                        movq %r9, %rax
                        shlq $3, %rax
                        vmovsd (%rsi,%rax), %xmm0
                        vmovsd -8(%rsi,%rax), %xmm1
                        vmovsd 8(%rsi,%rax), %xmm2
                        movq %rax, %rcx
                        subq %r9, %rcx
                        vmovsd (%rsi,%rcx), %xmm3
                        addq %r9, %rcx
                        addq %r9, %rcx
                        vmovsd (%rsi,%rcx), %xmm4
                        subq %r8, %rcx
                        vmovsd (%rsi,%rcx), %xmm5
                        addq %r8, %rcx
                        addq %r8, %rcx
                        vmovsd (%rsi,%rcx), %xmm6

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
                        
                        movq %r9, %rax
                        shlq $3, %rax
                        vmovsd %xmm7, (%rdi,%rax)

                        incq %r9
                        jmp .Lk_BA

                    .Lvector_BA:
                        movq %r9, %rax
                        shlq $3, %rax
                        vmovupd (%rsi,%rax), %ymm0
                        vmovupd -8(%rsi,%rax), %ymm1
                        vmovupd 8(%rsi,%rax), %ymm2
                        
                        movq %rax, %rcx
                        subq %r9, %rcx
                        vmovupd (%rsi,%rcx), %ymm3
                        addq %r9, %rcx
                        addq %r9, %rcx
                        vmovupd (%rsi,%rcx), %ymm4
                        subq %r8, %rcx
                        vmovupd (%rsi,%rcx), %ymm5
                        addq %r8, %rcx
                        addq %r8, %rcx
                        vmovupd (%rsi,%rcx), %ymm6

                        vaddpd %ymm1, %ymm2, %ymm7
                        vaddpd %ymm3, %ymm7, %ymm7
                        vaddpd %ymm4, %ymm7, %ymm7
                        vaddpd %ymm5, %ymm7, %ymm7
                        vaddpd %ymm6, %ymm7, %ymm7

                        vmulpd %ymm0, %ymm11, %ymm12
                        vsubpd %ymm12, %ymm7, %ymm7
                        vmulpd %ymm10, %ymm7, %ymm7
                        vaddpd %ymm0, %ymm7, %ymm7

                        vmovupd %ymm7, (%rdi,%rax)

                        addq $4, %r9
                        jmp .Lk_BA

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
