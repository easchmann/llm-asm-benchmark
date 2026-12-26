    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve dimensions and pointers in nonvolatile registers.
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8,  %rbx              # tmp
    movq    %r9,  %rbp              # A
    movq    56(%rsp), %r8           # B
    movq    64(%rsp), %r9           # C
    movq    72(%rsp), %r10          # D

    vbroadcastsd %xmm0, %ymm0        # alpha
    vbroadcastsd %xmm1, %ymm1        # beta

    subq    $32, %rsp
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, 24(%rsp)           # nj rounded down to a multiple of 4

    #
    # tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j]
    #
    # Traverse a row of tmp and rows of B so that the inner loop can
    # operate on four adjacent doubles at once.
    #
    movq    %rbp, %rsi               # current row of A
    movq    %rbx, %rdi               # current row of tmp
    xorl    %r11d, %r11d             # i

.Ltmp_row:
    xorl    %ecx, %ecx               # j
    vxorpd  %ymm4, %ymm4, %ymm4

.Ltmp_zero_vector:
    cmpq    24(%rsp), %rcx
    jae     .Ltmp_zero_scalar
    vmovups %ymm4, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Ltmp_zero_vector

.Ltmp_zero_scalar:
    cmpq    %r13, %rcx
    jae     .Ltmp_zero_done
    vmovsd  %xmm4, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Ltmp_zero_scalar

.Ltmp_zero_done:
    xorl    %ecx, %ecx               # k
    movq    %r8, %rdx                # current row of B

.Ltmp_k:
    cmpq    %r14, %rcx
    jae     .Ltmp_row_done

    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2      # alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax               # j

.Ltmp_j_vector:
    cmpq    24(%rsp), %rax
    jae     .Ltmp_j_scalar

    vmovups (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm3
    vmovups (%rdi,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Ltmp_j_vector

.Ltmp_j_scalar:
    cmpq    %r13, %rax
    jae     .Ltmp_next_k

    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vmovsd  (%rdi,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)

    incq    %rax
    jmp     .Ltmp_j_scalar

.Ltmp_next_k:
    incq    %rcx
    leaq    (%rdx,%r13,8), %rdx      # next row of B
    jmp     .Ltmp_k

.Ltmp_row_done:
    leaq    (%rsi,%r14,8), %rsi      # next row of A
    leaq    (%rdi,%r13,8), %rdi      # next row of tmp
    incq    %r11
    cmpq    %r12, %r11
    jb      .Ltmp_row

    #
    # D[i,j] = beta * D[i,j] + sum_k tmp[i,k] * C[k,j]
    #
    movq    %r15, %rax
    andq    $-4, %rax
    movq    %rax, 24(%rsp)           # nl rounded down to a multiple of 4

    movq    %rbx, %rsi               # current row of tmp
    movq    %r10, %rdi               # current row of D
    xorl    %r11d, %r11d             # i

.Ld_row:
    xorl    %ecx, %ecx               # j

.Ld_scale_vector:
    cmpq    24(%rsp), %rcx
    jae     .Ld_scale_scalar
    vmovups (%rdi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2      # D * beta
    vmovups %ymm2, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Ld_scale_vector

.Ld_scale_scalar:
    cmpq    %r15, %rcx
    jae     .Ld_scale_done
    vmovsd  (%rdi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Ld_scale_scalar

.Ld_scale_done:
    xorl    %ecx, %ecx               # k
    movq    %r9, %rdx                # current row of C

.Ld_k:
    cmpq    %r13, %rcx
    jae     .Ld_row_done

    vbroadcastsd (%rsi,%rcx,8), %ymm2 # tmp[i,k]
    xorl    %eax, %eax               # j

.Ld_j_vector:
    cmpq    24(%rsp), %rax
    jae     .Ld_j_scalar

    vmovups (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm3
    vmovups (%rdi,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Ld_j_vector

.Ld_j_scalar:
    cmpq    %r15, %rax
    jae     .Ld_next_k

    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vmovsd  (%rdi,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)

    incq    %rax
    jmp     .Ld_j_scalar

.Ld_next_k:
    incq    %rcx
    leaq    (%rdx,%r15,8), %rdx      # next row of C
    jmp     .Ld_k

.Ld_row_done:
    leaq    (%rsi,%r13,8), %rsi      # next row of tmp
    leaq    (%rdi,%r15,8), %rdi      # next row of D
    incq    %r11
    cmpq    %r12, %r11
    jb      .Ld_row

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
