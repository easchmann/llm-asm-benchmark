    .text
    .globl cg
    .type cg, @function

# cg(nx, ny, nz, iters, b, x, work)
# rdi = nx, rsi = ny, rdx = nz, rcx = iters
# r8  = b, r9 = x, stack +8 = work

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp           # space for locals

    # Save arguments
    movq    %rdi, -8(%rbp)      # nx
    movq    %rsi, -16(%rbp)     # ny
    movq    %rdx, -24(%rbp)     # nz
    movq    %rcx, -32(%rbp)     # iters
    movq    %r8, %rbx           # b
    movq    %r9, %r12           # x
    movq    16(%rbp), %r13      # work

    # S = nx*ny*nz
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, %r14          # S

    # Pointer setup:
    # r13 = p
    # r15 = Ap = r13 + S
    # r11 = r  = r15 + S
    leaq    (%r13,%r14), %r15
    leaq    (%r15,%r14), %r11

    # ------------------------------------------------------------------
    # Step: Compute Ap = A*x
    xorl    %ecx, %ecx          # index i
.L_ax_loop:
    cmpq    %r14, %rcx
    jge     .L_ax_done

    # decompose index -> (i,j,k)
    movq    %rcx, %rax
    xorl    %edx, %edx
    divq    -24(%rbp)           # nz
    movq    %rdx, %r8           # k
    xorl    %edx, %edx
    divq    -16(%rbp)           # ny
    movq    %rdx, %r9           # j
    movq    %rax, %r10          # i

    # idx = ((i*ny + j)*nz + k)
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    addq    %r9, %rax
    imulq   -24(%rbp), %rax
    addq    %r8, %rax
    movq    %rax, %rdx          # idx

    # 6*x[idx]
    movsd   (%r12,%rdx,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0        # 6*x

    # i-1
    cmpq    $0, %r10
    je      .L_ax_im1_no
    leaq    -1(%r10), %rax
    imulq   -16(%rbp), %rax
    addq    %r9, %rax
    imulq   -24(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_im1_no:
    # i+1
    movq    -8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r10
    jge     .L_ax_ip1_no
    leaq    1(%r10), %rax
    imulq   -16(%rbp), %rax
    addq    %r9, %rax
    imulq   -24(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_ip1_no:
    # j-1
    cmpq    $0, %r9
    je      .L_ax_jm1_no
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    leaq    -1(%r9), %rsi
    addq    %rsi, %rax
    imulq   -24(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_jm1_no:
    # j+1
    movq    -16(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r9
    jge     .L_ax_jp1_no
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    leaq    1(%r9), %rsi
    addq    %rsi, %rax
    imulq   -24(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_jp1_no:
    # k-1
    cmpq    $0, %r8
    je      .L_ax_km1_no
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    addq    %r9, %rax
    imulq   -24(%rbp), %rax
    leaq    -1(%r8), %rsi
    addq    %rsi, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_km1_no:
    # k+1
    movq    -24(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r8
    jge     .L_ax_kp1_no
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    addq    %r9, %rax
    imulq   -24(%rbp), %rax
    leaq    1(%r8), %rsi
    addq    %rsi, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_kp1_no:

    movsd   %xmm0, (%r15,%rdx,8)   # Ap[idx] = result
    incq    %rcx
    jmp     .L_ax_loop
.L_ax_done:

    # ----------------------------------------------
    # r = b - Ap
    xorl    %ecx, %ecx
.L_r_init_loop:
    cmpq    %r14, %rcx
    jge     .L_r_init_done
    movsd   (%rbx,%rcx,8), %xmm0
    movsd   (%r15,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_r_init_loop
.L_r_init_done:

    # p = r
    xorl    %ecx, %ecx
.L_p_init_loop:
    cmpq    %r14, %rcx
    jge     .L_p_init_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L_p_init_loop
.L_p_init_done:

    # r0 = r.r
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr_init_loop:
    cmpq    %r14, %rcx
    jge     .L_rr_init_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr_init_loop
.L_rr_init_done:
    movsd   %xmm0, -40(%rbp)   # r0

    # Main iteration loop
    movq    -32(%rbp), %rcx    # iters
.L_iter_loop:
    testq   %rcx, %rcx
    jle     .L_done

    # Compute Ap = A*p
    xorl    %edx, %edx
.L_ap_loop:
    cmpq    %r14, %rdx
    jge     .L_ap_done

    # decompose index -> (i,j,k)
    movq    %rdx, %rax
    xorl    %r8d, %r8d
    divq    -24(%rbp)           # nz
    movq    %rax, %rsi          # quotient
    movq    %rdx, %rdi          # k
    movq    %rsi, %rax
    xorl    %r8d, %r8d
    divq    -16(%rbp)           # ny
    movq    %rdx, %r8           # j
    movq    %rax, %r9           # i

    # idx = ((i*ny + j)*nz + k)
    movq    %r9, %rax
    imulq   -16(%rbp), %rax
    addq    %r8, %rax
    imulq   -24(%rbp), %rax
    addq    %rdi, %rax
    movq    %rax, %r10          # idx

    # 6*p[idx]
    movsd   (%r13,%r10,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0

    # i-1
    cmpq    $0, %r9
    je      .L_ap_im1no
    leaq    -1(%r9), %rax
    imulq   -16(%rbp), %rax
    addq    %r8, %rax
    imulq   -24(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_im1no:
    # i+1
    movq    -8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r9
    jge     .L_ap_ip1no
    leaq    1(%r9), %rax
    imulq   -16(%rbp), %rax
    addq    %r8, %rax
    imulq   -24(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_ip1no:
    # j-1
    cmpq    $0, %r8
    je      .L_ap_jm1no
    movq    %r9, %rax
    imulq   -16(%rbp), %rax
    leaq    -1(%r8), %rsi
    addq    %rsi, %rax
    imulq   -24(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_jm1no:
    # j+1
    movq    -16(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r8
    jge     .L_ap_jp1no
    movq    %r9, %rax
    imulq   -16(%rbp), %rax
    leaq    1(%r8), %rsi
    addq    %rsi, %rax
    imulq   -24(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_jp1no:
    # k-1
    cmpq    $0, %rdi
    je      .L_ap_km1no
    movq    %r9, %rax
    imulq   -16(%rbp), %rax
    addq    %r8, %rax
    imulq   -24(%rbp), %rax
    leaq    -1(%rdi), %rsi
    addq    %rsi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_km1no:
    # k+1
    movq    -24(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %rdi
    jge     .L_ap_kp1no
    movq    %r9, %rax
    imulq   -16(%rbp), %rax
    addq    %r8, %rax
    imulq   -24(%rbp), %rax
    leaq    1(%rdi), %rsi
    addq    %rsi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_kp1no:

    movsd   %xmm0, (%r15,%r10,8)   # Ap[idx]
    incq    %rdx
    jmp     .L_ap_loop
.L_ap_done:

    # pAp = p·Ap
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_pap_loop:
    cmpq    %r14, %rcx
    jge     .L_pap_done
    movsd   (%r13,%rcx,8), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_pap_loop
.L_pap_done:

    # alpha = r0 / pAp
    movsd   -40(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -48(%rbp)   # alpha

    # x += alpha * p
    xorl    %ecx, %ecx
.L_x_update_loop:
    cmpq    %r14, %rcx
    jge     .L_x_update_done
    movsd   (%r12,%rcx,8), %xmm0
    movsd   -48(%rbp), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rcx,8)
    incq    %rcx
    jmp     .L_x_update_loop
.L_x_update_done:

    # r -= alpha * Ap
    xorl    %ecx, %ecx
.L_r_update_loop:
    cmpq    %r14, %rcx
    jge     .L_r_update_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   -48(%rbp), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_r_update_loop
.L_r_update_done:

    # new_rr = r·r
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr_new_loop:
    cmpq    %r14, %rcx
    jge     .L_rr_new_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr_new_loop
.L_rr_new_done:
    movsd   %xmm0, -56(%rbp)   # new_rr

    # beta = new_rr / r0
    movsd   -40(%rbp), %xmm1
    movsd   -56(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -64(%rbp)   # beta

    # p = r + beta * p
    xorl    %ecx, %ecx
.L_p_update_loop:
    cmpq    %r14, %rcx
    jge     .L_p_update_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   -64(%rbp), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L_p_update_loop
.L_p_update_done:

    # r0 = new_rr
    movsd   -56(%rbp), %xmm0
    movsd   %xmm0, -40(%rbp)

    decq    %rcx                # decrement iteration counter
    jmp     .L_iter_loop

.L_done:
    # Return final r.r
    movsd   -40(%rbp), %xmm0

    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size cg, .-cg
