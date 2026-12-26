    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %rbx        # tsteps
    movq %rsi, %rbp        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Compute strides in bytes
    leaq (,%rbp,8), %r14   # row_stride = 8*n
    imulq %rbp, %r14       # plane_stride = 8*n*n (store in r14 for plane)
    movq %r14, %r15        # r15 = plane_stride (copy)

    # n_minus_2 for loops
    leaq -2(%rbp), %r11    # r11 = n-2

    # Time step loop
    movq %rbx, %rcx        # rcx = tsteps (loop counter)
.Ltime_loop:
    testq %rcx, %rcx
    jz .Ldone

    # ========== PHASE 1: B = f(A) ==========
    movq $1, %r8           # i = 1
.Li_loop1:
    cmpq %r11, %r8
    jg .Lphase1_done

    # Base for A[i][0][0] and B[i][0][0]
    movq %r8, %r9
    imulq %r15, %r9        # i * plane_stride
    movq %r12, %rax
    addq %r9, %rax         # rax = A[i][0][0]
    movq %r13, %rdx
    addq %r9, %rdx         # rdx = B[i][0][0]

    movq $1, %r10          # j = 1
.Lj_loop1:
    cmpq %r11, %r10
    jg .Lnext_i1

    # Compute addresses for this (i,j) row
    movq %r10, %r9
    imulq %r14, %r9        # j * row_stride
    movq %rax, %rsi
    addq %r9, %rsi         # rsi = &A[i][j][0]
    movq %rdx, %rdi
    addq %r9, %rdi         # rdi = &B[i][j][0]

    # k loop: for k=1 .. n-2
    movq $1, %r9           # k = 1

    # Vectorized part: process 4 doubles at a time while k+3 <= n-2
    cmpq $4, %r11
    jl .Lk_scalar1

    # vec_end = 1 + ((n-2)//4)*4
    movq %r11, %rax
    subq $1, %rax
    shrq $2, %rax
    leaq 1(,%rax,4), %rax
    movq %rax, %r2         # r2 = vec_end

.Lk_vec1:
    cmpq %r2, %r9
    jge .Lk_remainder1

    # Load 4 doubles from each neighbor
    movq %rsi, %rcx
    addq %r9, %rcx
    vmovupd (%rcx), %ymm0      # center
    vmovupd -8(%rcx), %ymm1    # left
    vmovupd 8(%rcx), %ymm2     # right
    vmovupd -%r15(%rcx), %ymm3 # front (j-1)
    vmovupd %r15(%rcx), %ymm4  # back (j+1)
    vmovupd -%r14(%rcx), %ymm5 # up (i-1)
    vmovupd %r14(%rcx), %ymm6  # down (i+1)

    # neighbor_sum = left+right+front+back+up+down
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7

    # diff = neighbor_sum - 6*center
    vbroadcastsd .Lsix(%rip), %ymm8
    vmulpd %ymm8, %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    # result = center + 0.125*diff
    vbroadcastsd .Leighth(%rip), %ymm8
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    # store to B
    vmovupd %ymm7, (%rdi,%r9)

    addq $4, %r9
    jmp .Lk_vec1

.Lk_remainder1:
    jmp .Lk_scalar_check1

.Lk_scalar1:
.Lk_scalar_check1:
    cmpq %r11, %r9
    jg .Lnext_j1

    # scalar compute for one k
    movq %rsi, %rcx
    addq %r9, %rcx
    movsd (%rcx), %xmm0
    movsd -8(%rcx), %xmm1
    movsd 8(%rcx), %xmm2
    movsd -%r15(%rcx), %xmm3
    movsd %r15(%rcx), %xmm4
    movsd -%r14(%rcx), %xmm5
    movsd %r14(%rcx), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6

    movsd %xmm0, %xmm7
    mulsd .Lsix(%rip), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Leighth(%rip), %xmm6
    addsd %xmm0, %xmm6

    movq %rdi, %rsi2
    addq %r9, %rsi2
    movsd %xmm6, (%rsi2)

    incq %r9
    jmp .Lk_scalar_check1

.Lnext_j1:
    incq %r10
    jmp .Lj_loop1

.Lnext_i1:
    incq %r8
    jmp .Li_loop1

.Lphase1_done:
    # Swap A and B pointers for next phase
    xchgq %r12, %r13

    # ========== PHASE 2: A = f(B)  ==========
    movq $1, %r8
.Li_loop2:
    cmpq %r11, %r8
    jg .Lphase2_done

    movq %r8, %r9
    imulq %r15, %r9
    movq %r12, %rax
    addq %r9, %rax
    movq %r13, %rdx
    addq %r9, %rdx

    movq $1, %r10
.Lj_loop2:
    cmpq %r11, %r10
    jg .Lnext_i2

    movq %r10, %r9
    imulq %r14, %r9
    movq %rax, %rsi
    addq %r9, %rsi
    movq %rdx, %rdi
    addq %r9, %rdi

    movq $1, %r9

    cmpq $4, %r11
    jl .Lk_scalar2

    movq %r11, %rax
    subq $1, %rax
    shrq $2, %rax
    leaq 1(,%rax,4), %rax
    movq %rax, %r2

.Lk_vec2:
    cmpq %r2, %r9
    jge .Lk_remainder2

    movq %rsi, %rcx
    addq %r9, %rcx
    vmovupd (%rcx), %ymm0
    vmovupd -8(%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2
    vmovupd -%r15(%rcx), %ymm3
    vmovupd %r15(%rcx), %ymm4
    vmovupd -%r14(%rcx), %ymm5
    vmovupd %r14(%rcx), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7

    vbroadcastsd .Lsix(%rip), %ymm8
    vmulpd %ymm8, %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    vbroadcastsd .Leighth(%rip), %ymm8
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rdi,%r9)

    addq $4, %r9
    jmp .Lk_vec2

.Lk_remainder2:
    jmp .Lk_scalar_check2

.Lk_scalar2:
.Lk_scalar_check2:
    cmpq %r11, %r9
    jg .Lnext_j2

    movq %rsi, %rcx
    addq %r9, %rcx
    movsd (%rcx), %xmm0
    movsd -8(%rcx), %xmm1
    movsd 8(%rcx), %xmm2
    movsd -%r15(%rcx), %xmm3
    movsd %r15(%rcx), %xmm4
    movsd -%r14(%rcx), %xmm5
    movsd %r14(%rcx), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6

    movsd %xmm0, %xmm7
    mulsd .Lsix(%rip), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Leighth(%rip), %xmm6
    addsd %xmm0, %xmm6

    movq %rdi, %rsi2
    addq %r9, %rsi2
    movsd %xmm6, (%rsi2)

    incq %r9
    jmp .Lk_scalar_check2

.Lnext_j2:
    incq %r10
    jmp .Lj_loop2

.Lnext_i2:
    incq %r8
    jmp .Li_loop2

.Lphase2_done:
    # Restore original A/B order
    xchgq %r12, %r13

    decq %rcx
    jmp .Ltime_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lsix:
    .double 6.0
.Leighth:
    .double 0.125
    .size heat3d, .-heat3d
