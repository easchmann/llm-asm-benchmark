    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    subq    $32, %rsp
    # [rsp+0]  = alpha
    # [rsp+8]  = r_dot
    # [rsp+16] = new_r_dot
    # [rsp+24] = beta

    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r11      # iters
    movq    %r8, %r10       # save b
    # r9 = x, we need to keep x pointer

    # Compute n = nx*ny*nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # rbx = n

    # ny*nz
    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r12      # r12 = ny*nz

    # work pointers:
    # r_ptr = r10 (b was in r10, but we need work pointer)
    # Actually r10 is work. Let me re-read the calling convention.
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, r10=work
    # So r10=work. I saved r8(b) into r10, but I already have work in r10.
    # Let me redo: I need b, x, and work pointers.
    # r10 = work (original), but I overwrote it with b.
    # Let me be more careful.

    addq    $32, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # Final clean implementation
    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    subq    $32, %rsp
    # [rsp+0]  = alpha
    # [rsp+8]  = r_dot
    # [rsp+16] = new_r_dot
    # [rsp+24] = beta

    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, r10=work
    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r11      # iters
    # r8=b, r9=x, r10=work (all preserved)

    # n = nx*ny*nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # rbx = n

    # ny_nz = ny*nz
    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r12      # r12 = ny*nz

    # Work array pointers:
    # r = work, p = work + n*8, tmp = work + 2n*8
    # We'll compute these on the fly using r10 (work) and rbx (n)

    # ============================================================
    # Helper: compute A*v into tmp (tmp = work + 2n*8)
    # v is pointed to by the register in %rax
    # tmp pointer will be in r10 for this block
    # ============================================================

    # ---- A*x: x=r9, tmp=work+2n*8 ----
    # Compute tmp_ptr = r10 + rbx*16 (i.e., work + 2*n*8 = work + n*16)
    lea     (%r10, %rbx, 16), %r10   # r10 = tmp_ptr

    xorq    %rax, %rax      # i = 0
.L_ax_i:
    cmpq    %r15, %rax
    jge     .L_ax_i_end
    xorq    %rcx, %rcx      # j = 0
.L_ax_j:
    cmpq    %r14, %rcx
    jge     .L_ax_i_next
    xorq    %rdx, %rdx      # k = 0
.L_ax_k:
    cmpq    %r13, %rdx
    jge     .L_ax_j_next

    # idx = (i*ny + j)*nz + k
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi

    # Load x[idx], compute 6*x
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    # -x[i-1,j,k]
    testq   %rax, %rax
    jz      .L_ax_no_im1
    subq    %r12, %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r12, %rdi
.L_ax_no_im1:
    # -x[i+1,j,k]
    cmpq    $1, %r15
    jle     .L_ax_no_ip1
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_ax_no_ip1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_ip1:
    # -x[i,j-1,k]
    testq   %rcx, %rcx
    jz      .L_ax_no_jm1
    subq    %r13, %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ax_no_jm1:
    # -x[i,j+1,k]
    cmpq    $1, %r14
    jle     .L_ax_no_jp1
    incq    %rcx
    cmpq    %r14, %rcx
    jge     .L_ax_no_jp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_jp1:
    # -x[i,j,k-1]
    testq   %rdx, %rdx
    jz      .L_ax_no_km1
    decq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ax_no_km1:
    # -x[i,j,k+1]
    cmpq    $1, %r13
    jle     .L_ax_no_kp1
    incq    %rdx
    cmpq    %r13, %rdx
    jge     .L_ax_no_kp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_kp1:

    # Store to tmp[idx]
    lea     (%r10, %rdi, 8), %rsi
    movsd   %xmm1, (%rsi)

    incq    %rdx
    jmp     .L_ax_k
.L_ax_j_next:
    incq    %rcx
    jmp     .L_ax_j
.L_ax_i_next:
    incq    %rax
    jmp     .L_ax_i
.L_ax_i_end:

    # Restore r10 to point to work (r_ptr)
    lea     (%r10, %rbx, -16), %r10   # r10 = work (r_ptr)

    # ---- r = b - tmp ----
    # r_ptr = r10, b = r8, tmp_ptr = r10 + n*16
    lea     (%r10, %rbx, 16), %r12    # r12 = tmp_ptr (reuse r12)
    xorq    %rax, %rax
.L_r0:
    cmpq    %rbx, %rax
    jge     .L_r0_end
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    lea     (%r10, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_r0
.L_r0_end:

    # ---- p = r ----
    # p_ptr = r10 + n*8
    lea     (%r10, %rbx, 8), %r12     # r12 = p_ptr
    xorq    %rax, %rax
.L_p0:
    cmpq    %rbx, %rax
    jge     .L_p0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_p0
.L_p0_end:

    # ---- r_dot = r^T r ----
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_rdot0:
    cmpq    %rbx, %rax
    jge     .L_rdot0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_rdot0
.L_rdot0_end:
    movsd   %xmm0, 8(%rsp)

    # ---- Iteration loop ----
    movq    %r11, %rax
.L_iter:
    testq   %rax, %rax
    jz      .L_iter_end

    # ---- A*p ----
    # p_ptr = r10 + n*8, tmp_ptr = r10 + n*16
    lea     (%r10, %rbx, 8), %r12     # r12 = p_ptr
    lea     (%r10, %rbx, 16), %r8     # r8 = tmp_ptr (reuse r8, b is no longer needed)

    xorq    %rcx, %rcx
.L_ap_i:
    cmpq    %r15, %rcx
    jge     .L_ap_i_end
    xorq    %rdx, %rdx
.L_ap_j:
    cmpq    %r14, %rdx
    jge     .L_ap_i_next
    xorq    %rsi, %rsi
.L_ap_k:
    cmpq    %r13, %rsi
    jge     .L_ap_j_next

    movq    %rcx, %rdi
    imulq   %r14, %rdi
    addq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi

    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rcx, %rcx
    jz      .L_ap_no_im1
    # need ny*nz; recompute since r12 was overwritten... wait r12=p_ptr
    # Let me use a different approach: compute ny*nz from r14*r13
    movq    %r14, %rax
    imulq   %r13, %rax
    subq    %rax, %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    # restore rdi: add back
    movq    %r14, %rax
    imulq   %r13, %rax
    addq    %rax, %rdi
.L_ap_no_im1:
    cmpq    $1, %r15
    jle     .L_ap_no_ip1
    incq    %rcx
    cmpq    %r15, %rcx
    jge     .L_ap_no_ip1
    incq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ap_no_ip1:
    testq   %rdx, %rdx
    jz      .L_ap_no_jm1
    subq    %r13, %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ap_no_jm1:
    cmpq    $1, %r14
    jle     .L_ap_no_jp1
    incq    %rdx
    cmpq    %r14, %rdx
    jge     .L_ap_no_jp1
    incq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ap_no_jp1:
    testq   %rsi, %rsi
    jz      .L_ap_no_km1
    decq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ap_no_km1:
    cmpq    $1, %r13
    jle     .L_ap_no_kp1
    incq    %rsi
    cmpq    %r13, %rsi
    jge     .L_ap_no_kp1
    incq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ap_no_kp1:

    lea     (%r8, %rdi, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rsi
    jmp     .L_ap_k
.L_ap_j_next:
    incq    %rdx
    jmp     .L_ap_j
.L_ap_i_next:
    incq    %rcx
    jmp     .L_ap_i
.L_ap_i_end:

    # ---- p^T A p ----
    xorps   %xmm1, %xmm1
    xorq    %rax, %rax
.L_pAp:
    cmpq    %rbx, %rax
    jge     .L_pAp_end
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    jmp     .L_pAp
.L_pAp_end:

    # alpha = r_dot / (p^T A p)
    movsd   8(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rsp)

    # ---- x += alpha*p, r -= alpha*tmp ----
    xorq    %rax, %rax
.L_upd:
    cmpq    %rbx, %rax
    jge     .L_upd_end
    movsd   0(%rsp), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r9, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rax
    jmp     .L_upd
.L_upd_end:

    # ---- new_r_dot = r^T r ----
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_nrdot:
    cmpq    %rbx, %rax
    jge     .L_nrdot_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_nrdot
.L_nrdot_end:
    movsd   %xmm0, 16(%rsp)

    # beta = new_r_dot / r_dot
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rsp)

    # ---- p = r + beta*p ----
    xorq    %rax, %rax
.L_pupd:
    cmpq    %rbx, %rax
    jge     .L_pupd_end
    movsd   24(%rsp), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rax
    jmp     .L_pupd
.L_pupd_end:

    # update r_dot
    movsd   16(%rsp), 8(%rsp)

    decq    %rax
    jmp     .L_iter
.L_iter_end:

    movsd   8(%rsp), %xmm0

    addq    $32, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cg, .-cg
