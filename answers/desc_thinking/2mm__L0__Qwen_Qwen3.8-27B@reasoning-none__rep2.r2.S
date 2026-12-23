    .section .text
    .globl mm2
    .type mm2, @function
    .align 16

mm2:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    pushq   %r10
    .cfi_adjust_cfa_offset 8
    pushq   %r11
    .cfi_adjust_cfa_offset 8

    # Allocate local space
    subq    $48, %rsp
    .cfi_adjust_cfa_offset 48

    # Save alpha (xmm0) and beta (xmm1) to stack
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # Load arguments
    movq    %rdi, %r14         # ni
    movq    %rsi, %r15         # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl

    # Stack arguments: after 7 pushes + 48 sub = 104 bytes from original rsp
    movq    112(%rsp), %rbx    # tmp
    movq    120(%rsp), %r10    # A
    movq    128(%rsp), %r11    # B
    movq    136(%rsp), %r12    # C
    movq    144(%rsp), %r13    # D

    # PART 1: tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    xorl    %eax, %eax         # i = 0
.Lp1_i:
    cmpq    %r14, %rax
    jge     .Lp1_done

    # Pointers for this i
    movq    %rax, %rdi
    imulq   16(%rsp), %rdi     # i * nk
    salq    $3, %rdi
    addq    %r10, %rdi         # A_row = A + i*nk*8

    xorl    %ecx, %ecx         # j = 0
.Lp1_j:
    cmpq    %r15, %rcx
    jge     .Lp1_jd

    # Pointers for this j
    xorps   %xmm0, %xmm0       # sum = 0.0
    movq    %rcx, %r8
    salq    $3, %r8
    addq    %r11, %r8          # B_col = B + j*8

    xorl    %edx, %edx         # k = 0
.Lp1_k:
    cmpq    16(%rsp), %rdx
    jge     .Lp1_kd

    # A[i*nk+k]
    movq    %rdx, %r9
    salq    $3, %r9
    movsd   (%rdi,%r9), %xmm1

    # B[k*nj+j]
    movq    %rdx, %r9
    imulq   %r15, %r9
    salq    $3, %r9
    movsd   (%r8,%r9), %xmm2

    # Accumulate: sum += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd   %xmm2, %xmm1
    movsd   0(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lp1_k
.Lp1_kd:

    # Store tmp[i*nj+j]
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%rbx,%rdi)

    incq    %rcx
    jmp     .Lp1_j
.Lp1_jd:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # PART 2: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]
    xorl    %eax, %eax         # i = 0
.Lp2_i:
    cmpq    %r14, %rax
    jge     .Lp2_done

    # Pointers for this i
    movq    %rax, %rdi
    imulq   %r15, %rdi         # i * nj
    salq    $3, %rdi
    addq    %rbx, %rdi         # tmp_row = tmp + i*nj*8

    movq    %rax, %r8
    imulq   24(%rsp), %r8      # i * nl
    salq    $3, %r8
    addq    %r13, %r8          # D_row = D + i*nl*8

    xorl    %ecx, %ecx         # j = 0
.Lp2_j:
    cmpq    24(%rsp), %rcx
    jge     .Lp2_jd

    # Load D[i*nl+j] and scale by beta
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r8,%rdi), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # C_col = C + j*8
    movq    %rcx, %r9
    salq    $3, %r9
    addq    %r12, %r9          # C_col

    # Sum over k
    xorl    %edx, %edx         # k = 0
.Lp2_k:
    cmpq    %r15, %rdx
    jge     .Lp2_kd

    # tmp[i*nj+k]
    movq    %rdx, %r11
    salq    $3, %r11
    movsd   (%rdi,%r11), %xmm1

    # C[k*nl+j]
    movq    %rdx, %r11
    imulq   24(%rsp), %r11
    salq    $3, %r11
    movsd   (%r9,%r11), %xmm2

    # Accumulate: D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lp2_k
.Lp2_kd:

    # Store D[i*nl+j]
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%r8,%rdi)

    incq    %rcx
    jmp     .Lp2_j
.Lp2_jd:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
    addq    $48, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .cfi_endproc
