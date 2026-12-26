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
    subq    $16, %rsp
    .cfi_adjust_cfa_offset 16

    # Save alpha (xmm0) and beta (xmm1) to stack
    movsd   %xmm0, -24(%rsp)     # alpha at -24(%rsp)
    movsd   %xmm1, -16(%rsp)     # beta at -16(%rsp)

    # Load arguments
    movq    %rdi, %r14         # ni
    movq    %rsi, %r15         # nj
    movq    %rdx, %rbx         # nk
    movq    %rcx, %r12         # nl

    # Stack arguments:
    # On entry, rsp points to the first stack argument
    # Args:
    # 1. ni (rdi)
    # 2. nj (rsi)
    # 3. nk (rdx)
    # 4. nl (rcx)
    # 5. alpha (xmm0)
    # 6. beta (xmm1)
    # 7. tmp (stack[0])
    # 8. A (stack[1])
    # 9. B (stack[2])
    # 10. C (stack[3])
    # 11. D (stack[4])
    #
    # We pushed 7 registers: rsp is now entry_rsp - 56
    # Then subq $16, %rsp: rsp is now entry_rsp - 72
    # So entry_rsp = rsp + 72
    #
    # tmp is at entry_rsp + 0 = rsp + 72
    # A is at entry_rsp + 8 = rsp + 80
    # B is at entry_rsp + 16 = rsp + 88
    # C is at entry_rsp + 24 = rsp + 96
    # D is at entry_rsp + 32 = rsp + 104

    movq    72(%rsp), %r13      # tmp
    movq    80(%rsp), %r10      # A
    movq    88(%rsp), %r11      # B
    movq    96(%rsp), %r8       # C
    movq    104(%rsp), %r9      # D

    # PART 1: tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    # i loop
    xorl    %eax, %eax         # i = 0
.Lp1_i:
    cmpq    %r14, %rax
    jge     .Lp1_done

    # Pointers for this i
    movq    %rax, %rdi
    imulq   %rbx, %rdi         # i * nk
    salq    $3, %rdi
    addq    %r10, %rdi         # A_row = A + i*nk*8

    # j loop
    xorl    %ecx, %ecx         # j = 0
.Lp1_j:
    cmpq    %r15, %rcx
    jge     .Lp1_jd

    # Pointers for this j
    xorps   %xmm0, %xmm0       # sum = 0.0
    movq    %rcx, %r8
    salq    $3, %r8            # j * 8
    addq    %r11, %r8          # B_col = B + j*8

    # k loop
    xorl    %edx, %edx         # k = 0
.Lp1_k:
    cmpq    %rbx, %rdx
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
    movsd   -24(%rsp), %xmm2   # alpha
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
    movsd   %xmm0, (%r13,%rdi)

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
    addq    %r13, %rdi         # rdi = tmp_row

    movq    %rax, %r11
    imulq   %r12, %r11         # i * nl
    salq    $3, %r11
    addq    %r9, %r11          # r11 = D_row

    # j loop
    xorl    %ecx, %ecx         # j = 0
.Lp2_j:
    cmpq    %r12, %rcx
    jge     .Lp2_jd

    # Load D[i*nl+j] and scale by beta
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r11,%rdi), %xmm0
    movsd   -16(%rsp), %xmm1   # beta
    mulsd   %xmm1, %xmm0

    # C_col = C + j*8
    movq    %rcx, %r10
    salq    $3, %r10
    addq    %r8, %r10          # r10 = C + j*8

    # k loop
    xorl    %edx, %edx         # k = 0
.Lp2_k:
    cmpq    %r15, %rdx
    jge     .Lp2_kd

    # tmp[i*nj+k]
    movq    %rdx, %rsi
    salq    $3, %rsi
    movsd   (%rdi,%rsi), %xmm1

    # C[k*nl+j]
    movq    %rdx, %rsi
    imulq   %r12, %rsi
    salq    $3, %rsi
    movsd   (%r10,%rsi), %xmm2

    # Accumulate: D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lp2_k
.Lp2_kd:

    # Store D[i*nl+j]
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%r11,%rdi)

    incq    %rcx
    jmp     .Lp2_j
.Lp2_jd:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .cfi_endproc

    .size mm2, .-mm2
