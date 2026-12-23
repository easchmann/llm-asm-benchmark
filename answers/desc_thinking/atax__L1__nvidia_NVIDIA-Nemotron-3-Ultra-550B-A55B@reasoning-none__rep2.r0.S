.section .text
.globl atax
.type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12       # m
    movq %rsi, %r13       # n
    movq %rdx, %r14       # A
    movq %rcx, %r15       # x
    # r8 = y, r9 = tmp

    # Initialize y to zero
    testq %r13, %r13
    jle .L_init_y_done
    xorq %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
.L_init_y_vec:
    cmpq $4, %r13
    jl .L_init_y_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    addq $4, %rax
    subq $4, %r13
    jmp .L_init_y_vec
.L_init_y_scalar:
    testq %r13, %r13
    je .L_init_y_done
    vmovsd %xmm0, (%r8,%rax,8)
    incq %rax
    decq %r13
    jmp .L_init_y_scalar
.L_init_y_done:

    # Restore n
    movq %rsi, %r13

    xorq %r11, %r11       # i = 0
.L_outer_loop:
    cmpq %r12, %r11
    jge .L_outer_done

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    vxorpd %ymm1, %ymm1, %ymm1   # sum vector
    xorq %rax, %rax              # j = 0
    leaq (%r14,%r11,8), %rdi     # base_A_i = A + i*n*8 (will multiply by n later)
    # Actually, A[i*n + j] => base = A + i*n*8
    imulq %r13, %r11, %rbx       # rbx = i*n
    leaq (%r14,%rbx,8), %rdi     # rdi = &A[i*n]

.L_inner_vec:
    cmpq %r13, %rax
    jge .L_inner_hadd
    leaq 32(%rax), %rdx
    cmpq %r13, %rdx
    jg .L_inner_hadd

    vmovupd (%rdi,%rax,8), %ymm2
    vmovupd (%r15,%rax,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    jmp .L_inner_vec

.L_inner_hadd:
    cmpq %r13, %rax
    jge .L_store_tmp

    # Process 2 elements
    leaq 16(%rax), %rdx
    cmpq %r13, %rdx
    jg .L_inner_scalar2
    vmovupd (%rdi,%rax,8), %xmm2
    vmovupd (%r15,%rax,8), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    addq $2, %rax
    jmp .L_inner_hadd

.L_inner_scalar2:
    vmovsd (%rdi,%rax,8), %xmm2
    vmovsd (%r15,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .L_inner_hadd

.L_store_tmp:
    # Horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%r11,8)

    # Update y: y[j] += A[i][j] * tmp[i]
    vmovsd (%r9,%r11,8), %xmm4
    vbroadcastsd %xmm4, %ymm4    # broadcast tmp[i]

    xorq %rax, %rax
.L_update_vec:
    cmpq %r13, %rax
    jge .L_update_hadd
    leaq 32(%rax), %rdx
    cmpq %r13, %rdx
    jg .L_update_hadd

    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm2, (%r8,%rax,8), %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq $4, %rax
    jmp .L_update_vec

.L_update_hadd:
    cmpq %r13, %rax
    jge .L_next_i
    leaq 16(%rax), %rdx
    cmpq %r13, %rdx
    jg .L_update_scalar2
    vmovupd (%rdi,%rax,8), %xmm2
    vmulpd %xmm4, %xmm2, %xmm2
    vaddpd %xmm2, (%r8,%rax,8), %xmm3
    vmovupd %xmm3, (%r8,%rax,8)
    addq $2, %rax
    jmp .L_update_hadd

.L_update_scalar2:
    vmovsd (%rdi,%rax,8), %xmm2
    vmulsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm2, (%r8,%rax,8), %xmm3
    vmovsd %xmm3, (%r8,%rax,8)
    incq %rax
    jmp .L_update_hadd

.L_next_i:
    incq %r11
    jmp .L_outer_loop

.L_outer_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
