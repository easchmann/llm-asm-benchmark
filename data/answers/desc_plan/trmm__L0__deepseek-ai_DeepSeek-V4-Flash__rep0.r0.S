.globl trmm
.type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B

    # broadcast alpha
    vbroadcastsd %xmm0, %ymm1

    xorl %r8d, %r8d          # i = 0
.L_i_loop:
    cmpq %rbx, %r8
    jge .L_done

    # k = i + 1
    leaq 1(%r8), %r9          # r9 = i+1

    # compute row offset for B[i] in bytes: i * n * 8
    movq %r8, %rax
    imulq %r12, %rax
    shlq $3, %rax            # byte offset for row i

    # Save row i pointer
    leaq (%r14,%rax), %r15   # r15 = B + i*n*8

.L_k_loop:
    cmpq %rbx, %r9
    jge .L_alpha_mul

    # compute A[k*m + i] address
    movq %r9, %rax           # k
    imulq %rbx, %rax         # k*m
    addq %r8, %rax           # + i
    shlq $3, %rax            # *8
    movsd (%r13,%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # compute B[k] base offset: k*n*8
    movq %r9, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %r10   # r10 = B + k*n*8

    xorl %r11d, %r11d        # j = 0
.L_j_vec:
    movq %r11, %rax
    addq $4, %rax
    cmpq %r12, %rax
    jg .L_j_tail

    # load B[k][j..j+3]
    vmovupd (%r10,%r11,8), %ymm3
    # load B[i][j..j+3]
    vmovupd (%r15,%r11,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r15,%r11,8)

    addq $4, %r11
    jmp .L_j_vec

.L_j_tail:
    cmpq %r12, %r11
    jge .L_k_done

    movsd (%r10,%r11,8), %xmm3
    movsd (%r15,%r11,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    movsd %xmm4, (%r15,%r11,8)

    incq %r11
    jmp .L_j_tail

.L_k_done:
    incq %r9
    jmp .L_k_loop

.L_alpha_mul:
    # multiply row i by alpha
    xorl %r11d, %r11d        # j = 0
.L_alpha_vec:
    movq %r11, %rax
    addq $4, %rax
    cmpq %r12, %rax
    jg .L_alpha_tail

    vmovupd (%r15,%r11,8), %ymm5
    vmulpd %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%r11,8)

    addq $4, %r11
    jmp .L_alpha_vec

.L_alpha_tail:
    cmpq %r12, %r11
    jge .L_i_next

    movsd (%r15,%r11,8), %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, (%r15,%r11,8)

    incq %r11
    jmp .L_alpha_tail

.L_i_next:
    incq %r8
    jmp .L_i_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size trmm, .-trmm
