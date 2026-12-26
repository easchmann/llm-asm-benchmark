.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r9            # n
    movq %rsi, %r10           # A
    xorq %r8, %r8             # j = 0
    leaq (,%r9,8), %r11       # stride = n * 8

.L_outer_loop:
    cmpq %r9, %r8
    jge .L_return_zero        # if j >= n, return 0

    # row_j = A + j * stride
    movq %r8, %rax
    imulq %r11, %rax
    addq %r10, %rax
    movq %rax, %r13           # save row_j base

    # &A[j][j] = row_j + j*8
    leaq (%rax,%r8,8), %rbx

    # load diagonal
    movsd (%rbx), %xmm0

    # sum of squares of row_j[0..j-1]
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rcx, %rcx           # k = 0
    testq %r8, %r8
    jz .L_diag_done

.L_dp_vec_loop_j:
    leaq 4(%rcx), %rdx
    cmpq %r8, %rdx
    jg .L_dp_scalar_loop_j

    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rcx
    jmp .L_dp_vec_loop_j

.L_dp_scalar_loop_j:
    cmpq %rcx, %r8
    je .L_dp_hadd_j
    movsd (%r13,%rcx,8), %xmm2
    mulsd %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    jmp .L_dp_scalar_loop_j

.L_dp_hadd_j:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0   # d -= sum_sq

.L_diag_done:
    # check d > 0
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    ja .L_positive

.L_non_positive:
    movq %r8, %rax
    incq %rax
    jmp .L_return

.L_positive:
    vsqrtsd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rbx)          # store sqrt(d)

    vbroadcastsd %xmm0, %ymm4    # broadcast d for division

    # i loop: i = j+1 .. n-1
    movq %r8, %r12
    incq %r12
    cmpq %r12, %r9
    jle .L_next_j

.L_i_loop:
    # row_i = A + i * stride
    movq %r12, %rax
    imulq %r11, %rax
    addq %r10, %rax

    # s = A[i][j]
    movsd (%rax,%r8,8), %xmm0

    # dot product row_i[0..j-1] * row_j[0..j-1]
    vxorpd %ymm5, %ymm5, %ymm5
    xorq %rcx, %rcx
    testq %r8, %r8
    jz .L_dot_done_i

.L_dp_vec_loop_i:
    leaq 4(%rcx), %rdx
    cmpq %r8, %rdx
    jg .L_dp_scalar_loop_i

    vmovupd (%rax,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm5, %ymm5
    addq $4, %rcx
    jmp .L_dp_vec_loop_i

.L_dp_scalar_loop_i:
    cmpq %rcx, %r8
    je .L_dp_hadd_i
    movsd (%rax,%rcx,8), %xmm2
    mulsd (%r13,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    incq %rcx
    jmp .L_dp_scalar_loop_i

.L_dp_hadd_i:
    vextractf128 $1, %ymm5, %xmm2
    vaddpd %xmm2, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vsubsd %xmm5, %xmm0, %xmm0   # s -= dot

.L_dot_done_i:
    vdivsd %xmm4, %xmm0, %xmm0   # s /= d
    movsd %xmm0, (%rax,%r8,8)    # store L[i][j]

    incq %r12
    cmpq %r12, %r9
    jl .L_i_loop

.L_next_j:
    incq %r8
    jmp .L_outer_loop

.L_return_zero:
    xorq %rax, %rax

.L_return:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size cholesky, .-cholesky
