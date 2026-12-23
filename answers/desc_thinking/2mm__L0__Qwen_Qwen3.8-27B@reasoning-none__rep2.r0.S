    .section .text
    .globl mm2
    .type mm2, @function
    .align 16

mm2:
    .cfi_startproc
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    movq    %rsp, %rbp
    .cfi_def_cfa_register %rbp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    .cfi_offset %rbx, -8
    .cfi_offset %r12, -16
    .cfi_offset %r13, -24
    .cfi_offset %r14, -32
    .cfi_offset %r15, -40
    .cfi_adjust_cfa_offset 32

    subq    $32, %rsp
    .cfi_adjust_cfa_offset 32

    # Save alpha, beta
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    # Load args
    movq    8(%rbp),  %r10    # ni
    movq    16(%rbp), %r11    # nj
    movq    24(%rbp), %r12    # nk
    movq    32(%rbp), %r13    # nl
    movq    40(%rbp), %r14    # tmp
    movq    48(%rbp), %rbx    # A
    movq    56(%rbp), %r15    # B
    movq    64(%rbp), %r8     # C
    movq    72(%rbp), %r9     # D

    # Save C ptr to stack to avoid clobbering
    movq    %r8, 16(%rsp)
    movq    %r9, 24(%rsp)

    # PART 1
    xorl    %eax, %eax
.Lp1_i:
    cmpq    %r10, %rax
    jge     .Lp1_done
    xorl    %ecx, %ecx
.Lp1_j:
    cmpq    %r11, %rcx
    jge     .Lp1_jd
    xorps   %xmm0, %xmm0
    xorl    %edx, %edx
.Lp1_k:
    cmpq    %r12, %rdx
    jge     .Lp1_kd
    # A[i*nk+k]
    movq    %rax, %rdi
    imulq   %r12, %rdi
    addq    %rdx, %rdi
    salq    $3, %rdi
    movsd   (%rbx,%rdi), %xmm1
    # B[k*nj+j]
    movq    %rdx, %rdi
    imulq   %r11, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r15,%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lp1_k
.Lp1_kd:
    movq    %rax, %rdi
    imulq   %r11, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%r14,%rdi)
    incq    %rcx
    jmp     .Lp1_j
.Lp1_jd:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # PART 2
    xorl    %eax, %eax
.Lp2_i:
    cmpq    %r10, %rax
    jge     .Lp2_done
    xorl    %ecx, %ecx
.Lp2_j:
    cmpq    %r13, %rcx
    jge     .Lp2_jd
    # Load D
    movq    %rax, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movq    24(%rsp), %r9
    movsd   (%r9,%rdi), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorl    %edx, %edx
.Lp2_k:
    cmpq    %r11, %rdx
    jge     .Lp2_kd
    # tmp[i*nj+k]
    movq    %rax, %rdi
    imulq   %r11, %rdi
    addq    %rdx, %rdi
    salq    $3, %rdi
    movsd   (%r14,%rdi), %xmm1
    # C[k*nl+j]
    movq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movq    16(%rsp), %r8
    movsd   (%r8,%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lp2_k
.Lp2_kd:
    movq    %rax, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movq    24(%rsp), %r9
    movsd   %xmm0, (%r9,%rdi)
    incq    %rcx
    jmp     .Lp2_j
.Lp2_jd:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .cfi_endproc
