    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    # Stack layout after prologue:
    # [rbp] = old rbp, [rbp+8] = return address
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F, [rbp+40] = C, [rbp+48] = D, [rbp+56] = G

    # Save sizes
    movq %rdi, %r15           # ni
    movq %rsi, %r14           # nj
    movq %rdx, %r13           # nk
    movq %rcx, %r12           # nl
    movq %r8,  %rbx           # nm

    # Save pointers
    movq %r9, %r9             # E base (keep)

    # Compute E = A*B
    movq %r9, %rax            # E base
    movq 8(%rbp), %r10        # A base
    movq 16(%rbp), %r11       # B base

    xorq %r8, %r8             # i = 0
.Li_E:
    xorq %r9, %r9             # j = 0
.Lj_E:
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r10, %r10           # k = 0
.Lk_E:
    # A[i][k] at A + (i*nk + k)*8
    movq %r8, %rcx
    imulq %r13, %rcx          # i * nk
    addq %r10, %rcx           # + k
    shlq $3, %rcx
    movq 8(%rbp), %rdi        # A base
    vbroadcastsd (%rdi,%rcx), %ymm1
    # B[k][j] at B + (k*nj + j)*8
    movq %r10, %rcx
    imulq %r14, %rcx          # k * nj
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    movq 16(%rbp), %rdi       # B base
    vmovupd (%rdi,%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r10
    cmpq %r13, %r10
    jl .Lk_E
    # Store E[i][j] at E + (i*nj + j)*8
    movq %r8, %rcx
    imulq %r14, %rcx          # i * nj
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    movq %r9, %rsi            # save j
    movq 0(%rbp), %rax        # restore E base
    vmovupd %ymm0, (%rax,%rcx)
    movq %rsi, %r9            # restore j
    incq %r9
    cmpq %r14, %r9
    jl .Lj_E
    incq %r8
    cmpq %r15, %r8
    jl .Li_E

    # Compute F = C*D
    movq 24(%rbp), %rax       # F base
    movq 32(%rbp), %r10       # C base
    movq 40(%rbp), %r11       # D base

    xorq %r8, %r8             # i = 0
.Li_F:
    xorq %r9, %r9             # j = 0
.Lj_F:
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r10, %r10           # k = 0
.Lk_F:
    # C[i][k] at C + (i*nm + k)*8
    movq %r8, %rcx
    imulq %rbx, %rcx          # i * nm
    addq %r10, %rcx           # + k
    shlq $3, %rcx
    movq 32(%rbp), %rdi       # C base
    vbroadcastsd (%rdi,%rcx), %ymm1
    # D[k][j] at D + (k*nl + j)*8
    movq %r10, %rcx
    imulq %r12, %rcx          # k * nl
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    movq 40(%rbp), %rdi       # D base
    vmovupd (%rdi,%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r10
    cmpq %rbx, %r10
    jl .Lk_F
    # Store F[i][j] at F + (i*nl + j)*8
    movq %r8, %rcx
    imulq %r12, %rcx          # i * nl
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    movq 24(%rbp), %rax       # F base
    vmovupd %ymm0, (%rax,%rcx)
    incq %r9
    cmpq %r12, %r9
    jl .Lj_F
    incq %r8
    cmpq %r14, %r8
    jl .Li_F

    # Compute G = E*F
    movq 48(%rbp), %rax       # G base
    movq 0(%rbp), %r10        # E base
    movq 24(%rbp), %r11       # F base

    xorq %r8, %r8             # i = 0
.Li_G:
    xorq %r9, %r9             # j = 0
.Lj_G:
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r10, %r10           # k = 0
.Lk_G:
    # E[i][k] at E + (i*nj + k)*8
    movq %r8, %rcx
    imulq %r14, %rcx          # i * nj
    addq %r10, %rcx           # + k
    shlq $3, %rcx
    vbroadcastsd (%r10,%rcx), %ymm1
    # F[k][j] at F + (k*nl + j)*8
    movq %r10, %rcx
    imulq %r12, %rcx          # k * nl
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    vmovupd (%r11,%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r10
    cmpq %r14, %r10           # nj = number of columns in E
    jl .Lk_G
    # Store G[i][j] at G + (i*nl + j)*8
    movq %r8, %rcx
    imulq %r12, %rcx          # i * nl
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    vmovupd %ymm0, (%rax,%rcx)
    incq %r9
    cmpq %r12, %r9
    jl .Lj_G
    incq %r8
    cmpq %r15, %r8
    jl .Li_G

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm3, .-mm3
