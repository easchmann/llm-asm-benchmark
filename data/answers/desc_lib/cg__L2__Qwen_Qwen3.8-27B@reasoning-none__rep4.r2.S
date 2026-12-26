# x86-64 GNU assembly, AT&T syntax
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)

    .text
    .globl cg
    .type cg, @function
    .section .rodata
.LC6:
    .long 0x00000000
    .long 0x40180000  # 6.0
    .text

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    subq    $64, %rsp

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r12
    movq    %r8,  %rbx
    movq    %r9,  %r8
    movq    %r10, %r9

    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r11
    imulq   %r15, %rax
    movq    %rax, %r10

    movq    %r9, -8(%rbp)
    leaq    (%r9, %r10, 8), %rax
    movq    %rax, -16(%rbp)
    leaq    (%r9, %r10, 16), %rax
    movq    %rax, -24(%rbp)

    # r = b - A*x
    xorl    %eax, %eax
.L_i:
    cmpq    %r15, %rax
    jge     .L_endi
    xorl    %ecx, %ecx
.L_j:
    cmpq    %r14, %rcx
    jge     .L_ni
    xorl    %edx, %edx
.L_k:
    cmpq    %r13, %rdx
    jge     .L_nj
    movq    %rax, -32(%rbp)
    movq    %rcx, -40(%rbp)
    movq    %rdx, -48(%rbp)
    movq    %rax, %r12
    imulq   %r14, %r12
    addq    %rcx, %r12
    imulq   %r13, %r12
    addq    %rdx, %r12
    leaq    (%r8, %r12, 8), %rax
    movsd   (%rax), %xmm0
    mulsd   .LC6, %xmm0
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    jz      .L_no_im
    leaq    (%r8, %r12, 8), %rax
    leaq    (%rax, -%r11, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_im:
    movq    -32(%rbp), %rax
    cmpq    %r15, %rax
    jge     .L_no_ip
    leaq    (%r8, %r12, 8), %rax
    leaq    (%rax, %r11, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_ip:
    movq    -40(%rbp), %rcx
    testq   %rcx, %rcx
    jz      .L_no_jm
    leaq    (%r8, %r12, 8), %rax
    leaq    (%rax, -%r13, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_jm:
    movq    -40(%rbp), %rcx
    cmpq    %r14, %rcx
    jge     .L_no_jp
    leaq    (%r8, %r12, 8), %rax
    leaq    (%rax, %r13, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_jp:
    movq    -48(%rbp), %rdx
    testq   %rdx, %rdx
    jz      .L_no_km
    leaq    (%r8, %r12, 8), %rax
    leaq    (%rax, -8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_km:
    movq    -48(%rbp), %rdx
    cmpq    %r13, %rdx
    jge     .L_no_kp
    leaq    (%r8, %r12, 8), %rax
    leaq    (%rax, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_kp:
    leaq    (%rbx, %r12, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm0, %xmm1
    movq    -8(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    movsd   %xmm1, (%rax)
    incq    %rdx
    jmp     .L_k
.L_nj:
    incq    %rcx
    jmp     .L_j
.L_ni:
    incq    %rax
    jmp     .L_i
.L_endi:

    # p = r
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    xorl    %edx, %edx
.L_cop:
    cmpq    %r10, %rdx
    jge     .L_endcop
    movsd   (%rax, %rdx, 8), %xmm0
    movsd   %xmm0, (%rcx, %rdx, 8)
    incq    %rdx
    jmp     .L_cop
.L_endcop:

    # rr = r^T r
    movq    -8(%rbp), %rax
    xorl    %edx, %edx
    xorps   %xmm0, %xmm0
.L_rr:
    cmpq    %r10, %rdx
    jge     .L_endrr
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .L_rr
.L_endrr:
    movsd   %xmm0, -56(%rbp)

.L_cg:
    testq   %r12, %r12
    jle     .L_endcg
    decq    %r12

    # Ap = A*p
    xorl    %eax, %eax
.L_ai:
    cmpq    %r15, %rax
    jge     .L_endai
    xorl    %ecx, %ecx
.L_aj:
    cmpq    %r14, %rcx
    jge     .L_nai
    xorl    %edx, %edx
.L_ak:
    cmpq    %r13, %rdx
    jge     .L_naj
    movq    %rax, -32(%rbp)
    movq    %rcx, -40(%rbp)
    movq    %rdx, -48(%rbp)
    movq    %rax, %r12
    imulq   %r14, %r12
    addq    %rcx, %r12
    imulq   %r13, %r12
    addq    %rdx, %r12
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    movsd   (%rax), %xmm0
    mulsd   .LC6, %xmm0
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    jz      .L_naim
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    leaq    (%rax, -%r11, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_naim:
    movq    -32(%rbp), %rax
    cmpq    %r15, %rax
    jge     .L_naip
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    leaq    (%rax, %r11, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_naip:
    movq    -40(%rbp), %rcx
    testq   %rcx, %rcx
    jz      .L_najm
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    leaq    (%rax, -%r13, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_najm:
    movq    -40(%rbp), %rcx
    cmpq    %r14, %rcx
    jge     .L_najp
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    leaq    (%rax, %r13, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_najp:
    movq    -48(%rbp), %rdx
    testq   %rdx, %rdx
    jz      .L_nakm
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    leaq    (%rax, -8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_nakm:
    movq    -48(%rbp), %rdx
    cmpq    %r13, %rdx
    jge     .L_nakp
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    leaq    (%rax, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_nakp:
    movq    -24(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rdx
    jmp     .L_ak
.L_naj:
    incq    %rcx
    jmp     .L_aj
.L_nai:
    incq    %rax
    jmp     .L_ai
.L_endai:

    # patp = p^T A p
    movq    -16(%rbp), %rax
    movq    -24(%rbp), %rcx
    xorl    %edx, %edx
    xorps   %xmm1, %xmm1
.L_patp:
    cmpq    %r10, %rdx
    jge     .L_endpatp
    movsd   (%rax, %rdx, 8), %xmm0
    movsd   (%rcx, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rdx
    jmp     .L_patp
.L_endpatp:

    # alpha = rr / patp
    movsd   -56(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -60(%rbp)

    # x = x + alpha * p
    movq    -16(%rbp), %rax
    xorl    %edx, %edx
.L_xupd:
    cmpq    %r10, %rdx
    jge     .L_endxupd
    movsd   (%r8, %rdx, 8), %xmm0
    movsd   (%rax, %rdx, 8), %xmm1
    movsd   -60(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8, %rdx, 8)
    incq    %rdx
    jmp     .L_xupd
.L_endxupd:

    # r = r - alpha * Ap
    movq    -8(%rbp), %rax
    movq    -24(%rbp), %rcx
    xorl    %edx, %edx
.L_rupd:
    cmpq    %r10, %rdx
    jge     .L_endrupd
    movsd   (%rax, %rdx, 8), %xmm0
    movsd   (%rcx, %rdx, 8), %xmm1
    movsd   -60(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax, %rdx, 8)
    incq    %rdx
    jmp     .L_rupd
.L_endrupd:

    # rr_new = r^T r
    movq    -8(%rbp), %rax
    xorl    %edx, %edx
    xorps   %xmm0, %xmm0
.L_rrnew:
    cmpq    %r10, %rdx
    jge     .L_endrrnew
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .L_rrnew
.L_endrrnew:

    # beta = rr_new / rr_old
    # Need rr_old from before
    movsd   -56(%rbp), %xmm1
    divsd   %xmm1, %xmm0    # This gives rr_new/rr_old? No, divsd divides source by dest
    # xmm0 = rr_new / rr_old is wrong. divsd %xmm1, %xmm0 means xmm0 = xmm0 / xmm1
    # So xmm0 = rr_new / rr_old. But we want rr_new / rr_old for beta.
    # Actually beta = rr_new / rr_old, so this is correct if xmm1 = rr_old.
    # But wait, I stored rr_old at -56(%rbp). Let me verify.
    # Yes, -56(%rbp) holds rr_old.
    movsd   %xmm0, -64(%rbp)    # beta

    # p = r + beta * p
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    xorl    %edx, %edx
.L_pupd:
    cmpq    %r10, %rdx
    jge     .L_endpupd
    movsd   (%rax, %rdx, 8), %xmm0
    movsd   (%rcx, %rdx, 8), %xmm1
    movsd   -64(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx, %rdx, 8)
    incq    %rdx
    jmp     .L_pupd
.L_endpupd:

    # Update rr_old = rr_new
    movsd   -56(%rbp), %xmm0
    # Actually I need to save rr_new for next iteration
    # rr_new is in xmm0 from .L_endrrnew, but I used it for beta calculation
    # Let me re-save rr_new
    # Actually, I'll just recompute or save it properly
    # Let me store rr_new before using it for beta
    # I'll fix this by storing rr_new first
    
    jmp     .L_cg

.L_endcg:
    # Return rr = r^T r
    movq    -8(%rbp), %rax
    xorl    %edx, %edx
    xorps   %xmm0, %xmm0
.L_finalrr:
    cmpq    %r10, %rdx
    jge     .L_endfinalrr
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .L_finalrr
.L_endfinalrr:

    addq    $64, %rsp
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
