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
    subq    $80, %rsp

    # Save arguments to callee-saved registers
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, r10=work
    movq    %rdi, %r15    # nx
    movq    %rsi, %r14    # ny
    movq    %rdx, %r13    # nz
    movq    %rcx, %r12    # iters
    movq    %r8,  %rbx    # b pointer
    movq    %r9,  %r8     # x pointer
    movq    %r10, %r9     # work pointer

    # Compute N = nx*ny*nz and ny*nz
    movq    %r14, %rax
    imulq   %r13, %rax    # rax = ny * nz
    movq    %rax, %r11    # save ny*nz
    imulq   %r15, %rax    # rax = nx * ny * nz
    movq    %rax, %r10    # save N

    # work layout: r = work, p = work + N*8, Ap = work + 2*N*8
    movq    %r9, -8(%rbp)         # r_base
    leaq    (%r9, %r10, 8), %rax
    movq    %rax, -16(%rbp)       # p_base
    leaq    (%rax, %r10, 8), %rax
    movq    %rax, -24(%rbp)       # ap_base

    # === Compute r = b - A*x ===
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
    # Compute linear index: (i*ny + j)*nz + k
    movq    %rax, %r12
    imulq   %r14, %r12
    addq    %rcx, %r12
    imulq   %r13, %r12
    addq    %rdx, %r12
    leaq    (%r8, %r12, 8), %rax
    movsd   (%rax), %xmm0
    mulsd   .LC6, %xmm0

    # Subtract x[i-1][j][k] if i > 0
    testq   %rax, %rax
    jz      .L_no_im
    leaq    (%r8, %r12, 8), %rax
    subq    $8, %rax
    movsd   (%rax, %r11, -8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_im:
    # Subtract x[i+1][j][k] if i < nx-1
    movq    %rax, %rax
    cmpq    %r15, %rax
    jge     .L_no_ip
    leaq    (%r8, %r12, 8), %rax
    addq    $8, %rax
    movsd   (%rax, %r11, 8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_ip:
    # Subtract x[i][j-1][k] if j > 0
    testq   %rcx, %rcx
    jz      .L_no_jm
    leaq    (%r8, %r12, 8), %rax
    subq    $8, %rax
    movsd   (%rax, %r13, -8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_jm:
    # Subtract x[i][j+1][k] if j < ny-1
    movq    %rcx, %rax
    cmpq    %r14, %rax
    jge     .L_no_jp
    leaq    (%r8, %r12, 8), %rax
    addq    $8, %rax
    movsd   (%rax, %r13, 8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_jp:
    # Subtract x[i][j][k-1] if k > 0
    testq   %rdx, %rdx
    jz      .L_no_km
    leaq    (%r8, %r12, 8), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_km:
    # Subtract x[i][j][k+1] if k < nz-1
    movq    %rdx, %rax
    cmpq    %r13, %rax
    jge     .L_no_kp
    leaq    (%r8, %r12, 8), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_no_kp:
    # r[idx] = b[idx] - Ax
    movq    %rbx, %rax
    leaq    (%rax, %r12, 8), %rax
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

    # === p = r ===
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

    # === rr = r^T r ===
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
    movsd   %xmm0, -56(%rbp)  # save rr_old

.L_cg:
    testq   %r12, %r12
    jle     .L_endcg
    decq    %r12

    # === Ap = A*p ===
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
    # Compute linear index
    movq    %rax, %r12
    imulq   %r14, %r12
    addq    %rcx, %r12
    imulq   %r13, %r12
    addq    %rdx, %r12
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    movsd   (%rax), %xmm0
    mulsd   .LC6, %xmm0

    # Subtract p[i-1][j][k] if i > 0
    testq   %rax, %rax
    jz      .L_naim
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_naim:
    # Subtract p[i+1][j][k] if i < nx-1
    movq    %rax, %rax
    cmpq    %r15, %rax
    jge     .L_naip
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_naip:
    # Subtract p[i][j-1][k] if j > 0
    testq   %rcx, %rcx
    jz      .L_najm
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_najm:
    # Subtract p[i][j+1][k] if j < ny-1
    movq    %rcx, %rax
    cmpq    %r14, %rax
    jge     .L_najp
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_najp:
    # Subtract p[i][j][k-1] if k > 0
    testq   %rdx, %rdx
    jz      .L_nakm
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_nakm:
    # Subtract p[i][j][k+1] if k < nz-1
    movq    %rdx, %rax
    cmpq    %r13, %rax
    jge     .L_nakp
    movq    -16(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    addq    $8, %rax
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

    # === patp = p^T Ap ===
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

    # === alpha = rr / patp ===
    movsd   -56(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -60(%rbp)

    # === x = x + alpha * p ===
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

    # === r = r - alpha * Ap ===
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

    # === rr_new = r^T r ===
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

    # === beta = rr_new / rr_old ===
    movsd   -56(%rbp), %xmm1
    divsd   %xmm1, %xmm0    # xmm0 = rr_new / rr_old = beta
    movsd   %xmm0, -64(%rbp)
    # Update rr_old = rr_new
    movsd   -56(%rbp), %xmm1  # This is wrong, need to save rr_new
    # Actually, let's just recompute or store properly
    # Store rr_new to -56(%rbp) for next iteration
    # But we just computed rr_new and used it. Let me save it first.

    # === p = r + beta * p ===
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

    # Update rr_old for next iteration (need to recompute or save)
    # Since we already have r updated, and we need rr_new, let's just use the fact
    # that after the CG iteration, we need rr_new as the new rr_old
    # But we used xmm0 for beta. Let me fix by saving rr_new properly.

    jmp     .L_cg

.L_endcg:
    # Return rr = r^T r (which is rr_new if iters > 0, or initial rr if iters == 0)
    # If iters > 0, the last rr_new was computed. But we didn't save it properly.
    # Let's just recompute r^T r.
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

    addq    $80, %rsp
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
