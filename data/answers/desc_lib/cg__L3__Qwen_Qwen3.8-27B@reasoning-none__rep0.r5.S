    .text
    .globl cg
    .type cg, @function

    .p2align 4

cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # r12=nx, r13=ny, r14=nz, r15=iters, r10=b, r11=x, rbx=work
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %r10
    movq    %r9,  %r11
    movq    8(%rbp), %rbx

    # n = nx*ny*nz at -8(%rbp)
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rbp)

    # ny_nz at -16(%rbp)
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -16(%rbp)

    # r_ptr at -24(%rbp) = work + n*8
    movq    -8(%rbp), %rax
    imulq   $8, %rax
    leaq    (%rbx, %rax), %rax
    movq    %rax, -24(%rbp)

    # p_ptr at -32(%rbp) = work + 2n*8
    movq    -8(%rbp), %rax
    imulq   $16, %rax
    leaq    (%rbx, %rax), %rax
    movq    %rax, -32(%rbp)

    # x_ptr at -40(%rbp)
    movq    %r11, -40(%rbp)

    # ===== Compute A*x into work[0..n-1] =====
    movq    $0, %rcx
.L_ax_i:
    cmpq    %r12, %rcx
    jge     .L_ax_done
    movq    $0, %rdx
.L_ax_j:
    cmpq    %r13, %rdx
    jge     .L_ax_ni
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    imulq   %r14, %rax
    movq    $0, %rsi
.L_ax_k:
    cmpq    %r14, %rsi
    jge     .L_ax_nj
    leaq    (%rax, %rsi), %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    testq   %rcx, %rcx
    jz      .L_ax_1
    movq    -16(%rbp), %rax
    subq    %rax, %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_1:
    movq    %r12, %rax
    decq    %rax
    cmpq    %rcx, %rax
    jge     .L_ax_2
    movq    -16(%rbp), %rax
    addq    %rax, %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_2:
    testq   %rdx, %rdx
    jz      .L_ax_3
    movq    %r14, %rax
    subq    %rax, %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_3:
    movq    %r13, %rax
    decq    %rax
    cmpq    %rdx, %rax
    jge     .L_ax_4
    movq    %r14, %rax
    addq    %rax, %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_4:
    testq   %rsi, %rsi
    jz      .L_ax_5
    decq    %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_5:
    movq    %r14, %rax
    decq    %rax
    cmpq    %rsi, %rax
    jge     .L_ax_6
    incq    %rdi
    movq    -40(%rbp), %rax
    leaq    (%rax, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_6:
    leaq    (%rbx, %rdi, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rsi
    jmp     .L_ax_k
.L_ax_nj:
    incq    %rdx
    jmp     .L_ax_j
.L_ax_ni:
    incq    %rcx
    jmp     .L_ax_i
.L_ax_done:

    # ===== r = b - A*x =====
    movq    -24(%rbp), %rax     # r_ptr
    movq    -8(%rbp), %rcx      # n
    xorq    %rdx, %rdx
    movq    %r10, %rsi          # b
    movq    %rbx, %rdi          # aresult
.L_rinit:
    testq   %rcx, %rcx
    jz      .L_rinit_done
    leaq    (%rsi, %rdx, 8), %r8
    leaq    (%rdi, %rdx, 8), %r9
    leaq    (%rax, %rdx, 8), %r11
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)
    incq    %rdx
    decq    %rcx
    jmp     .L_rinit
.L_rinit_done:

    # ===== p = r =====
    movq    -24(%rbp), %rax     # r_ptr
    movq    -32(%rbp), %rdi     # p_ptr
    movq    -8(%rbp), %rcx      # n
    xorq    %rdx, %rdx
.L_pcopy:
    testq   %rcx, %rcx
    jz      .L_pcopy_done
    leaq    (%rax, %rdx, 8), %rsi
    leaq    (%rdi, %rdx, 8), %r9
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%r9)
    incq    %rdx
    decq    %rcx
    jmp     .L_pcopy
.L_pcopy_done:

    # ===== rr = r.r =====
    movq    -24(%rbp), %rax     # r_ptr
    movq    -8(%rbp), %rcx      # n
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0
.L_rr:
    testq   %rcx, %rcx
    jz      .L_rr_done
    leaq    (%rax, %rdx, 8), %rsi
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    decq    %rcx
    jmp     .L_rr
.L_rr_done:
    movsd   %xmm0, -48(%rbp)    # save rr

    # ===== Main CG loop =====
    movq    %r15, %rax          # iters remaining
.L_cg_check:
    testq   %rax, %rax
    jz      .L_cg_done

    # --- Compute A*p into work[0..n-1] ---
    movq    -32(%rbp), %r11     # p_ptr as source
    movq    $0, %rcx
.L_ap_i:
    cmpq    %r12, %rcx
    jge     .L_ap_done
    movq    $0, %rdx
.L_ap_j:
    cmpq    %r13, %rdx
    jge     .L_ap_ni
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    imulq   %r14, %rax
    movq    $0, %rsi
.L_ap_k:
    cmpq    %r14, %rsi
    jge     .L_ap_nj
    leaq    (%rax, %rsi), %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    testq   %rcx, %rcx
    jz      .L_ap_1
    movq    -16(%rbp), %rax
    subq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_1:
    movq    %r12, %rax
    decq    %rax
    cmpq    %rcx, %rax
    jge     .L_ap_2
    movq    -16(%rbp), %rax
    addq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_2:
    testq   %rdx, %rdx
    jz      .L_ap_3
    movq    %r14, %rax
    subq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_3:
    movq    %r13, %rax
    decq    %rax
    cmpq    %rdx, %rax
    jge     .L_ap_4
    movq    %r14, %rax
    addq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_4:
    testq   %rsi, %rsi
    jz      .L_ap_5
    decq    %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_5:
    movq    %r14, %rax
    decq    %rax
    cmpq    %rsi, %rax
    jge     .L_ap_6
    incq    %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_6:
    leaq    (%rbx, %rdi, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rsi
    jmp     .L_ap_k
.L_ap_nj:
    incq    %rdx
    jmp     .L_ap_j
.L_ap_ni:
    incq    %rcx
    jmp     .L_ap_i
.L_ap_done:

    # --- pp = p.(A*p) ---
    movq    -32(%rbp), %rax     # p_ptr
    movq    -8(%rbp), %rcx      # n
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0
.L_pp:
    testq   %rcx, %rcx
    jz      .L_pp_done
    leaq    (%rax, %rdx, 8), %rsi
    leaq    (%rbx, %rdx, 8), %r9
    movsd   (%rsi), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    decq    %rcx
    jmp     .L_pp
.L_pp_done:
    movsd   -48(%rbp), %xmm1    # rr
    divsd   %xmm0, %xmm1        # alpha = rr/pp

    # --- x += alpha*p ---
    movq    -8(%rbp), %rcx      # n
    xorq    %rdx, %rdx
    movq    -32(%rbp), %rax     # p_ptr
    movq    -40(%rbp), %r11     # x ptr
.L_xup:
    testq   %rcx, %rcx
    jz      .L_xup_done
    leaq    (%r11, %rdx, 8), %rsi
    leaq    (%rax, %rdx, 8), %r9
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rsi), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rsi)
    incq    %rdx
    decq    %rcx
    jmp     .L_xup
.L_xup_done:

    # --- r -= alpha*(A*p) ---
    movq    -8(%rbp), %rcx
    xorq    %rdx, %rdx
    movq    -24(%rbp), %rax     # r_ptr
.L_rup:
    testq   %rcx, %rcx
    jz      .L_rup_done
    leaq    (%rax, %rdx, 8), %rsi
    leaq    (%rbx, %rdx, 8), %r9
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rsi), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%rsi)
    incq    %rdx
    decq    %rcx
    jmp     .L_rup
.L_rup_done:

    # --- new_rr = r.r ---
    movq    -24(%rbp), %rax
    movq    -8(%rbp), %rcx
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0
.L_nrr:
    testq   %rcx, %rcx
    jz      .L_nrr_done
    leaq    (%rax, %rdx, 8), %rsi
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    decq    %rcx
    jmp     .L_nrr
.L_nrr_done:
    movsd   -48(%rbp), %xmm1    # old rr
    divsd   %xmm1, %xmm0        # beta = new_rr/old_rr

    # --- p = r + beta*p ---
    movq    -8(%rbp), %rcx
    xorq    %rdx, %rdx
    movq    -24(%rbp), %rax     # r_ptr
    movq    -32(%rbp), %rdi     # p_ptr
.L_pup:
    testq   %rcx, %rcx
    jz      .L_pup_done
    leaq    (%rax, %rdx, 8), %rsi
    leaq    (%rdi, %rdx, 8), %r9
    movsd   (%r9), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%rsi), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)
    incq    %rdx
    decq    %rcx
    jmp     .L_pup
.L_pup_done:

    movsd   %xmm0, -48(%rbp)    # save new_rr as rr
    decq    %rax
    jmp     .L_cg_check

.L_cg_done:
    movsd   -48(%rbp), %xmm0

    # Epilogue
    movq    %rbp, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
