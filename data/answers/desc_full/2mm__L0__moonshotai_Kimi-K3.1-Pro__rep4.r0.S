    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Stack arguments: B, C, D.  Load them before adjusting the stack.
    movq    8(%rsp), %r10          # B
    movq    16(%rsp), %r11         # C
    movq    24(%rsp), %rax         # D

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # local outer-loop counter

    movq    %rdi, %r12             # ni
    movq    %rsi, %r13             # nj
    movq    %rdx, %r14             # nk
    movq    %rcx, %r15             # nl
    movq    %r8,  %rbx             # tmp base
    movq    %r9,  %rbp             # current A row
    movq    %rax, %r9              # D base

    # First product.  Iterating over k outside the vectorized j loop
    # preserves the accumulation order for each individual tmp element.
    vxorpd  %ymm6, %ymm6, %ymm6    # permanent zero vector
    movq    %r12, (%rsp)
    movq    %rbx, %rdi             # current tmp row

.Ltmp_row:
    # Zero the current tmp row.
    movq    %rdi, %rax
    movq    %r13, %rcx
    cmpq    $4, %rcx
    jb      .Ltmp_zero_tail

.Ltmp_zero_vec:
    vmovupd %ymm6, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Ltmp_zero_vec

.Ltmp_zero_tail:
    testq   %rcx, %rcx
    jz      .Ltmp_zero_done

.Ltmp_zero_scalar:
    vmovsd  %xmm6, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Ltmp_zero_scalar

.Ltmp_zero_done:
    movq    %rbp, %rdx             # current element of A row
    movq    %r10, %rax             # current B row/element
    movq    %r14, %rcx             # k count

.Ltmp_k:
    # xmm2 = alpha * A[i,k], replicated for vector operations.
    vmulsd  (%rdx), %xmm0, %xmm2
    addq    $8, %rdx
    vbroadcastsd %xmm2, %ymm2

    movq    %rdi, %r8              # tmp element pointer
    movq    %r13, %rsi             # j count
    cmpq    $4, %rsi
    jb      .Ltmp_j_tail

.Ltmp_j_vec:
    vmovupd (%r8), %ymm3
    vmulpd  (%rax), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq    $32, %r8
    addq    $32, %rax
    subq    $4, %rsi
    cmpq    $4, %rsi
    jae     .Ltmp_j_vec

.Ltmp_j_tail:
    testq   %rsi, %rsi
    jz      .Ltmp_k_next

.Ltmp_j_scalar:
    vmovsd  (%r8), %xmm3
    vmulsd  (%rax), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)
    addq    $8, %r8
    addq    $8, %rax
    decq    %rsi
    jnz     .Ltmp_j_scalar

.Ltmp_k_next:
    decq    %rcx
    jnz     .Ltmp_k

    # rdx now points just past the A row; rax has advanced through B
    # but is reset to B's base for the next i.
    movq    %rdx, %rbp
    leaq    (%rdi,%r13,8), %rdi
    decq    (%rsp)
    jnz     .Ltmp_row

    # Second product: D = beta * D + tmp * C.
    movq    %r12, (%rsp)
    movq    %rbx, %rsi             # current tmp row
    movq    %r9, %rdi              # current D row
    vbroadcastsd %xmm1, %ymm5      # vector beta

.Ld_row:
    # Scale the current D row by beta.
    movq    %rdi, %rax
    movq    %r15, %rcx
    cmpq    $4, %rcx
    jb      .Ld_scale_tail

.Ld_scale_vec:
    vmovupd (%rax), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Ld_scale_vec

.Ld_scale_tail:
    testq   %rcx, %rcx
    jz      .Ld_scale_done

.Ld_scale_scalar:
    vmulsd  (%rax), %xmm1, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Ld_scale_scalar

.Ld_scale_done:
    movq    %rsi, %rdx             # current tmp element
    movq    %r11, %rax             # current C row/element
    movq    %r13, %rcx             # k count, k < nj

.Ld_k:
    vmovsd  (%rdx), %xmm2
    addq    $8, %rdx
    vbroadcastsd %xmm2, %ymm2

    movq    %rdi, %r8              # current D element
    movq    %r15, %r9              # j count, j < nl
    cmpq    $4, %r9
    jb      .Ld_j_tail

.Ld_j_vec:
    vmovupd (%r8), %ymm3
    vmulpd  (%rax), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq    $32, %r8
    addq    $32, %rax
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Ld_j_vec

.Ld_j_tail:
    testq   %r9, %r9
    jz      .Ld_k_next

.Ld_j_scalar:
    vmovsd  (%r8), %xmm3
    vmulsd  (%rax), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)
    addq    $8, %r8
    addq    $8, %rax
    decq    %r9
    jnz     .Ld_j_scalar

.Ld_k_next:
    decq    %rcx
    jnz     .Ld_k

    leaq    (%rsi,%r13,8), %rsi
    leaq    (%rdi,%r15,8), %rdi
    decq    (%rsp)
    jnz     .Ld_row

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
