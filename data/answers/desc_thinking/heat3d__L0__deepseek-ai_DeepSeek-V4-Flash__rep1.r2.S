    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx

    # Save arguments in callee-saved registers
    movq %rsi, %r12              # n
    movq %rdi, %r13              # tsteps
    movq %rdx, %r14              # A base
    movq %rcx, %r15              # B base

    # Precompute n^2 in %r11
    movq %r12, %r10
    imulq %r12, %r10              # n^2
    movq %r10, %r11

    # tsteps loop
    movq $0, %r8                 # t = 0
.Ltloop:
    cmpq %r13, %r8
    jge .Lend_t

    # ---- Forward: B = A + 0.125 * laplacian(A) ----
    movq $1, %rsi                # i
.Li1:
    movq %r12, %rax
    subq $1, %rax                # n-1
    cmpq %rax, %rsi
    jge .Ldone_i1

    movq $1, %rdi                # j
.Lj1:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rdi
    jge .Ldone_j1

    # inner k loop: from 1 to n-1
    movq $1, %rcx                # k
.Lk1:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rcx
    jge .Ldone_k1

    # flat index for (i,j,k) = ((i*n + j)*n + k)
    movq %rsi, %rax              # i
    imulq %r12, %rax              # i*n
    addq %rdi, %rax               # i*n + j
    imulq %r12, %rax              # (i*n + j)*n
    addq %rcx, %rax               # + k
    leaq (%r14,%rax,8), %rbx      # &A[i][j][k]

    # Load A(i,j,k)
    movsd (%rbx), %xmm1           # a_ij

    # A(i+1,j,k)
    movq %rsi, %rax
    addq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9), %xmm0            # a_ip1

    # A(i-1,j,k)
    movq %rsi, %rax
    subq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9), %xmm2            # a_im1

    # x-part: 0.125*(a_ip1 - 2*a_ij + a_im1)
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd .Lconst_125(%rip), %xmm3

    # A(i,j+1,k)
    movq %rdi, %rax
    addq $1, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9), %xmm4            # a_jp1

    # A(i,j-1,k)
    movq %rdi, %rax
    subq $1, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9), %xmm5            # a_jm1

    # y-part: 0.125*(a_jp1 - 2*a_ij + a_jm1)
    movsd %xmm4, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    mulsd .Lconst_125(%rip), %xmm6

    # A(i,j,k+1)
    movq %rcx, %rax
    addq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9), %xmm7            # a_kp1

    # A(i,j,k-1)
    movq %rcx, %rax
    subq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9), %xmm8            # a_km1

    # z-part: 0.125*(a_kp1 - 2*a_ij + a_km1)
    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9
    subsd %xmm1, %xmm9
    addsd %xmm8, %xmm9
    mulsd .Lconst_125(%rip), %xmm9

    # B[i][j][k] = a_ij + x_part + y_part + z_part
    addsd %xmm3, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm1, %xmm9

    # store to B(i,j,k) - note we use the index computed earlier in rax
    # We need to recompute because rax was clobbered. Let's use the saved rbx offset approach
    # Actually we can recompute simpler: index was (i*n+j)*n+k, and we can use the base+offset
    # Since rbx already points to A[i][j][k], we can compute the difference to B
    # But it's easier to just recompute the index
    movq %rsi, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %r9
    movsd %xmm9, (%r9)

    incq %rcx
    jmp .Lk1
.Ldone_k1:
    incq %rdi
    jmp .Lj1
.Ldone_j1:
    incq %rsi
    jmp .Li1
.Ldone_i1:

    # ---- Backward: A = B + 0.125 * laplacian(B) ----
    movq $1, %rsi
.Li2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rsi
    jge .Ldone_i2

    movq $1, %rdi
.Lj2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rdi
    jge .Ldone_j2

    movq $1, %rcx
.Lk2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rcx
    jge .Ldone_k2

    # flat index for (i,j,k)
    movq %rsi, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %rbx     # &B[i][j][k]

    # Load B(i,j,k)
    movsd (%rbx), %xmm1           # b_ij

    # B(i+1,j,k)
    movq %rsi, %rax
    addq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %r9
    movsd (%r9), %xmm0

    # B(i-1,j,k)
    movq %rsi, %rax
    subq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %r9
    movsd (%r9), %xmm2

    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd .Lconst_125(%rip), %xmm3

    # B(i,j+1,k)
    movq %rdi, %rax
    addq $1, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %r9
    movsd (%r9), %xmm4

    # B(i,j-1,k)
    movq %rdi, %rax
    subq $1, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %r9
    movsd (%r9), %xmm5

    movsd %xmm4, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    mulsd .Lconst_125(%rip), %xmm6

    # B(i,j,k+1)
    movq %rcx, %rax
    addq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r15,%rax,8), %r9
    movsd (%r9), %xmm7

    # B(i,j,k-1)
    movq %rcx, %rax
    subq $1, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r15,%rax,8), %r9
    movsd (%r9), %xmm8

    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9
    subsd %xmm1, %xmm9
    addsd %xmm8, %xmm9
    mulsd .Lconst_125(%rip), %xmm9

    addsd %xmm3, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm1, %xmm9

    # store to A(i,j,k) - recompute index
    movq %rsi, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %r9
    movsd %xmm9, (%r9)

    incq %rcx
    jmp .Lk2
.Ldone_k2:
    incq %rdi
    jmp .Lj2
.Ldone_j2:
    incq %rsi
    jmp .Li2
.Ldone_i2:

    incq %r8
    jmp .Ltloop
.Lend_t:

    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    leave
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lconst_125:
    .double 0.125
