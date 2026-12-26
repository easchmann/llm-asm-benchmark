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

    # Precompute constants
    movq %r12, %r11              # n^2 = n*n
    imulq %r12, %r11             # n^2
    movq %r11, %r10              # n^3 = n^2*n
    imulq %r12, %r10             # n^3

    # tsteps loop
    movq $0, %rbx                # t = 0
.Ltloop:
    cmpq %r13, %rbx
    jge .Lend_t

    # ---- Forward: B = A + 0.125 * laplacian(A) ----
    movq $1, %r8                 # i
.Li1:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge .Ldone_i1

    movq $1, %r9                 # j
.Lj1:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %r9
    jge .Ldone_j1

    # Compute base offset for (i,j) = (i*n + j)*n
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    movq %rax, %rsi              # base = (i*n + j)*n

    # inner k loop: from 1 to n-1
    movq $1, %rdi                # k
.Lk1:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rdi
    jge .Ldone_k1

    # Current index = base + k
    movq %rsi, %rax
    addq %rdi, %rax              # flat index for (i,j,k)
    leaq (%r14,%rax,8), %rcx     # &A[i][j][k]
    movsd (%rcx), %xmm1          # a_ij

    # A(i+1,j,k): index = base + n^2 + k
    movq %rsi, %rax
    addq %r11, %rax              # + n^2
    addq %rdi, %rax
    leaq (%r14,%rax,8), %rcx
    movsd (%rcx), %xmm0          # a_ip1

    # A(i-1,j,k): index = base - n^2 + k
    movq %rsi, %rax
    subq %r11, %rax
    addq %rdi, %rax
    leaq (%r14,%rax,8), %rcx
    movsd (%rcx), %xmm2          # a_im1

    # x-part: 0.125*(a_ip1 - 2*a_ij + a_im1)
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd .Lconst_125(%rip), %xmm3

    # A(i,j+1,k): index = base + n + k
    movq %rsi, %rax
    addq %r12, %rax              # + n
    addq %rdi, %rax
    leaq (%r14,%rax,8), %rcx
    movsd (%rcx), %xmm4          # a_jp1

    # A(i,j-1,k): index = base - n + k
    movq %rsi, %rax
    subq %r12, %rax
    addq %rdi, %rax
    leaq (%r14,%rax,8), %rcx
    movsd (%rcx), %xmm5          # a_jm1

    # y-part: 0.125*(a_jp1 - 2*a_ij + a_jm1)
    movsd %xmm4, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    mulsd .Lconst_125(%rip), %xmm6

    # A(i,j,k+1): index = base + k + 1
    movq %rsi, %rax
    addq %rdi, %rax
    addq $1, %rax
    leaq (%r14,%rax,8), %rcx
    movsd (%rcx), %xmm7          # a_kp1

    # A(i,j,k-1): index = base + k - 1
    movq %rsi, %rax
    addq %rdi, %rax
    subq $1, %rax
    leaq (%r14,%rax,8), %rcx
    movsd (%rcx), %xmm8          # a_km1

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

    # Store to B(i,j,k)
    movq %rsi, %rax
    addq %rdi, %rax
    leaq (%r15,%rax,8), %rcx
    movsd %xmm9, (%rcx)

    incq %rdi
    jmp .Lk1
.Ldone_k1:
    incq %r9
    jmp .Lj1
.Ldone_j1:
    incq %r8
    jmp .Li1
.Ldone_i1:

    # ---- Backward: A = B + 0.125 * laplacian(B) ----
    movq $1, %r8
.Li2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge .Ldone_i2

    movq $1, %r9
.Lj2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %r9
    jge .Ldone_j2

    # Compute base offset for (i,j)
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    movq %rax, %rsi              # base = (i*n + j)*n

    movq $1, %rdi
.Lk2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %rdi
    jge .Ldone_k2

    # Current index = base + k
    movq %rsi, %rax
    addq %rdi, %rax              # flat index for (i,j,k)
    leaq (%r15,%rax,8), %rcx     # &B[i][j][k]
    movsd (%rcx), %xmm1          # b_ij

    # B(i+1,j,k): index = base + n^2 + k
    movq %rsi, %rax
    addq %r11, %rax
    addq %rdi, %rax
    leaq (%r15,%rax,8), %rcx
    movsd (%rcx), %xmm0          # b_ip1

    # B(i-1,j,k): index = base - n^2 + k
    movq %rsi, %rax
    subq %r11, %rax
    addq %rdi, %rax
    leaq (%r15,%rax,8), %rcx
    movsd (%rcx), %xmm2          # b_im1

    # x-part
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd .Lconst_125(%rip), %xmm3

    # B(i,j+1,k): index = base + n + k
    movq %rsi, %rax
    addq %r12, %rax
    addq %rdi, %rax
    leaq (%r15,%rax,8), %rcx
    movsd (%rcx), %xmm4          # b_jp1

    # B(i,j-1,k): index = base - n + k
    movq %rsi, %rax
    subq %r12, %rax
    addq %rdi, %rax
    leaq (%r15,%rax,8), %rcx
    movsd (%rcx), %xmm5          # b_jm1

    # y-part
    movsd %xmm4, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    mulsd .Lconst_125(%rip), %xmm6

    # B(i,j,k+1): index = base + k + 1
    movq %rsi, %rax
    addq %rdi, %rax
    addq $1, %rax
    leaq (%r15,%rax,8), %rcx
    movsd (%rcx), %xmm7          # b_kp1

    # B(i,j,k-1): index = base + k - 1
    movq %rsi, %rax
    addq %rdi, %rax
    subq $1, %rax
    leaq (%r15,%rax,8), %rcx
    movsd (%rcx), %xmm8          # b_km1

    # z-part
    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9
    subsd %xmm1, %xmm9
    addsd %xmm8, %xmm9
    mulsd .Lconst_125(%rip), %xmm9

    # A[i][j][k] = b_ij + x_part + y_part + z_part
    addsd %xmm3, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm1, %xmm9

    # Store to A(i,j,k)
    movq %rsi, %rax
    addq %rdi, %rax
    leaq (%r14,%rax,8), %rcx
    movsd %xmm9, (%rcx)

    incq %rdi
    jmp .Lk2
.Ldone_k2:
    incq %r9
    jmp .Lj2
.Ldone_j2:
    incq %r8
    jmp .Li2
.Ldone_i2:

    incq %rbx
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
