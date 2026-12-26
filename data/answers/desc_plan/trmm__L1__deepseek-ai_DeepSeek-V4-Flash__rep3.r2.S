    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r8
    pushq   %r9

    vbroadcastsd %xmm0, %ymm3
    movsd   %xmm0, %xmm4

    xorl    %ebx, %ebx
.outer_loop:
    cmpq    %rdi, %rbx
    jge     .done

    # B_row_ptr = B + i*n*8
    movq    %rsi, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %rcx, %rax
    movq    %rax, %r14

    # A_col_base = A + (i+1)*m*8 + i*8
    movq    %rdi, %rax          # m
    shlq    $3, %rax            # m*8
    leaq    1(%rbx), %r13       # i+1
    imulq   %rax, %r13          # (i+1)*m*8
    movq    %rbx, %r15
    shlq    $3, %r15            # i*8
    addq    %rdx, %r13
    addq    %r15, %r13          # A_col_base
    movq    %r13, %r9           # save A_col_base

    # Middle loop over j in steps of 4
    xorl    %r12d, %r12d
    movq    %rsi, %r10
    andq    $-4, %r10

.vector_middle:
    cmpq    %r10, %r12
    jge     .remainder_start

    vxorpd  %ymm2, %ymm2, %ymm2

    # Inner loop
    movq    %r9, %r15           # A_col_ptr = A_col_base
    leaq    1(%rbx), %r13       # k = i+1

    # B_k_ptr = B + (i+1)*n*8 + j*8
    movq    %r13, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %r12, %r11
    shlq    $3, %r11
    addq    %rcx, %rax
    addq    %r11, %rax
    movq    %rax, %rbp

.inner_loop:
    cmpq    %rdi, %r13
    jge     .inner_done

    movsd   (%r15), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovupd (%rbp), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2

    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    incq    %r13
    jmp     .inner_loop

.inner_done:
    # Update B_i[j..j+3]
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %rbp
    vmovupd (%rbp), %ymm1
    vaddpd  %ymm1, %ymm2, %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)

    addq    $4, %r12
    jmp     .vector_middle

.remainder_start:
.remainder_loop:
    cmpq    %rsi, %r12
    jge     .outer_next

    # Scalar for this column j
    movq    %r9, %r15           # A_col_ptr = A_col_base
    vxorpd  %xmm1, %xmm1, %xmm1
    leaq    1(%rbx), %r13       # k = i+1

    movq    %r13, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %r12, %r11
    shlq    $3, %r11
    addq    %rcx, %rax
    addq    %r11, %rax
    movq    %rax, %rbp

.scalar_inner:
    cmpq    %rdi, %r13
    jge     .scalar_inner_done

    movsd   (%r15), %xmm0
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1

    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    incq    %r13
    jmp     .scalar_inner

.scalar_inner_done:
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %rbp
    movsd   (%rbp), %xmm2
    addsd   %xmm1, %xmm2
    mulsd   %xmm4, %xmm2
    movsd   %xmm2, (%rbp)

    incq    %r12
    jmp     .remainder_loop

.outer_next:
    incq    %rbx
    jmp     .outer_loop

.done:
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
