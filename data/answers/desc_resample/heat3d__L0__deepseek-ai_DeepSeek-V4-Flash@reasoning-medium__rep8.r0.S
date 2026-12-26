.section .rodata
.align 8
.LC2:
    .double 2.0
.LC0125:
    .double 0.125

.text
.globl heat3d
.type heat3d, @function
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %r15          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r8           # A
    movq %rcx, %r9           # B

    # r13 = n*n
    movq %r12, %r13
    imulq %r12, %r13

    # r14 = n-2 (max index for i,j,k)
    movq %r13, %r14
    subq $2, %r14

    # load constants
    movsd .LC2(%rip), %xmm12        # 2.0
    movsd .LC0125(%rip), %xmm13     # 0.125

.L_tstep_loop:
    testq %r15, %r15
    jle .L_done

    # -------------------------------------------------
    # Phase 1: B = f(A)
    # -------------------------------------------------
    movq $1, %r10            # i = 1
.L_i_loop1:
    cmpq %r10, %r14          # i > n-2 ?
    jg .L_i_done1

    # base_A_i = A + i*n2
    movq %r8, %rax
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %rcx, %rax          # rax = A + i*n2

    # base_B_i = B + i*n2
    movq %r9, %rdx
    addq %rcx, %rdx          # rdx = B + i*n2

    movq $1, %r11            # j = 1
.L_j_loop1:
    cmpq %r11, %r14          # j > n-2 ?
    jg .L_j_done1

    # rsi = base_A_i + j*n
    movq %r11, %rcx
    imulq %r12, %rcx
    movq %rax, %rsi
    addq %rcx, %rsi          # rsi = A + (i*n + j)*n

    # rdi = base_B_i + j*n
    movq %rdx, %rdi
    addq %rcx, %rdi          # rdi = B + (i*n + j)*n

    movq $1, %rbx            # k = 1
.L_k_loop1:
    cmpq %rbx, %r14          # k > n-2 ?
    jg .L_k_done1

    movq %rbx, %rcx          # k as index

    # A_center
    movq %rsi, %rax
    vmovsd (%rax,%rcx,8), %xmm0

    # A_im1 (i-1)
    movq %rsi, %rax
    subq %r13, %rax
    vmovsd (%rax,%rcx,8), %xmm1

    # A_ip1 (i+1)
    movq %rsi, %rax
    addq %r13, %rax
    vmovsd (%rax,%rcx,8), %xmm2

    # A_ijm1 (j-1)
    movq %rsi, %rax
    subq %r12, %rax
    vmovsd (%rax,%rcx,8), %xmm3

    # A_ijp1 (j+1)
    movq %rsi, %rax
    addq %r12, %rax
    vmovsd (%rax,%rcx,8), %xmm4

    # A_kminus1
    leaq -8(%rsi,%rcx,8), %rax
    vmovsd (%rax), %xmm5

    # A_kplus1
    leaq 8(%rsi,%rcx,8), %rax
    vmovsd (%rax), %xmm6

    # sum1 = A_ip1 - 2*A_center + A_im1
    vmovsd %xmm2, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9

    # sum2 = A_ijp1 - 2*A_center + A_ijm1
    vmovsd %xmm4, %xmm10
    vsubsd %xmm0, %xmm10, %xmm10
    vsubsd %xmm0, %xmm10, %xmm10
    vaddsd %xmm3, %xmm10, %xmm10

    # sum3 = A_kplus1 - 2*A_center + A_kminus1
    vmovsd %xmm6, %xmm11
    vsubsd %xmm0, %xmm11, %xmm11
    vsubsd %xmm0, %xmm11, %xmm11
    vaddsd %xmm5, %xmm11, %xmm11

    # total = sum1 + sum2 + sum3
    vaddsd %xmm10, %xmm11, %xmm11
    vaddsd %xmm9, %xmm11, %xmm11

    # result = A_center + 0.125 * total
    vmulsd %xmm13, %xmm11, %xmm11
    vaddsd %xmm0, %xmm11, %xmm0

    # store to B
    movq %rdi, %rax
    vmovsd %xmm0, (%rax,%rcx,8)

    incq %rbx
    jmp .L_k_loop1
.L_k_done1:

    incq %r11
    jmp .L_j_loop1
.L_j_done1:

    incq %r10
    jmp .L_i_loop1
.L_i_done1:

    # -------------------------------------------------
    # Phase 2: A = f(B)
    # -------------------------------------------------
    movq $1, %r10            # i = 1
.L_i_loop2:
    cmpq %r10, %r14
    jg .L_i_done2

    # base_B_i = B + i*n2
    movq %r9, %rax
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %rcx, %rax          # rax = B + i*n2

    # base_A_i = A + i*n2
    movq %r8, %rdx
    addq %rcx, %rdx          # rdx = A + i*n2

    movq $1, %r11            # j = 1
.L_j_loop2:
    cmpq %r11, %r14
    jg .L_j_done2

    movq %r11, %rcx
    imulq %r12, %rcx
    movq %rax, %rsi          # rsi = B + (i*n + j)*n
    addq %rcx, %rsi
    movq %rdx, %rdi          # rdi = A + (i*n + j)*n
    addq %rcx, %rdi

    movq $1, %rbx            # k = 1
.L_k_loop2:
    cmpq %rbx, %r14
    jg .L_k_done2

    movq %rbx, %rcx

    # B_center
    movq %rsi, %rax
    vmovsd (%rax,%rcx,8), %xmm0

    # B_im1
    movq %rsi, %rax
    subq %r13, %rax
    vmovsd (%rax,%rcx,8), %xmm1

    # B_ip1
    movq %rsi, %rax
    addq %r13, %rax
    vmovsd (%rax,%rcx,8), %xmm2

    # B_ijm1
    movq %rsi, %rax
    subq %r12, %rax
    vmovsd (%rax,%rcx,8), %xmm3

    # B_ijp1
    movq %rsi, %rax
    addq %r12, %rax
    vmovsd (%rax,%rcx,8), %xmm4

    # B_kminus1
    leaq -8(%rsi,%rcx,8), %rax
    vmovsd (%rax), %xmm5

    # B_kplus1
    leaq 8(%rsi,%rcx,8), %rax
    vmovsd (%rax), %xmm6

    # sum1 = B_ip1 - 2*B_center + B_im1
    vmovsd %xmm2, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9

    # sum2 = B_ijp1 - 2*B_center + B_ijm1
    vmovsd %xmm4, %xmm10
    vsubsd %xmm0, %xmm10, %xmm10
    vsubsd %xmm0, %xmm10, %xmm10
    vaddsd %xmm3, %xmm10, %xmm10

    # sum3 = B_kplus1 - 2*B_center + B_kminus1
    vmovsd %xmm6, %xmm11
    vsubsd %xmm0, %xmm11, %xmm11
    vsubsd %xmm0, %xmm11, %xmm11
    vaddsd %xmm5, %xmm11, %xmm11

    # total = sum1 + sum2 + sum3
    vaddsd %xmm10, %xmm11, %xmm11
    vaddsd %xmm9, %xmm11, %xmm11

    # result = B_center + 0.125 * total
    vmulsd %xmm13, %xmm11, %xmm11
    vaddsd %xmm0, %xmm11, %xmm0

    # store to A
    movq %rdi, %rax
    vmovsd %xmm0, (%rax,%rcx,8)

    incq %rbx
    jmp .L_k_loop2
.L_k_done2:

    incq %r11
    jmp .L_j_loop2
.L_j_done2:

    incq %r10
    jmp .L_i_loop2
.L_i_done2:

    decq %r15
    jmp .L_tstep_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size heat3d, .-heat3d
