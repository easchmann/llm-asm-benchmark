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
    subq    $64, %rsp

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx          # nx
    movq    %rsi, %r12          # ny
    movq    %rdx, %r13          # nz
    movq    %rcx, %r14          # iters
    movq    %r8, %r15           # b
    movq    %r9, %r8            # x (reuse r8)
    movq    16(%rbp), %r9       # work

    # S = nx*ny*nz
    movq    %rbx, %rax
    imulq   %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %r10          # S (r10 is caller-saved, we'll keep it in stack)

    # Save S to stack
    movq    %rax, -8(%rbp)

    # Pointer setup: work[0] = p, work[S] = Ap, work[2S] = r
    movq    %r9, %r11           # p
    leaq    (%r9,%r10), %rsi    # Ap
    leaq    (%rsi,%r10), %rdi   # r

    # ------------------------------------------------------------------
    # If iters == 0, compute r = b - A*x and return r·r
    testq   %r14, %r14
    jne     .L_has_iters

    # Compute Ap = A*x
    xorl    %ecx, %ecx          # index i
    movq    -8(%rbp), %r14      # S
.L_ax0_loop:
    cmpq    %r14, %rcx
    jge     .L_ax0_done

    # decompose index -> (i,j,k)
    movq    %rcx, %rax
    xorl    %edx, %edx
    divq    %r13               # nz
    movq    %rdx, %r9          # k
    xorl    %edx, %edx
    divq    %r12               # ny
    movq    %rdx, %r10         # j
    movq    %rax, %r11         # i

    # idx = ((i*ny + j)*nz + k)
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movq    %rax, %rdx          # idx

    # 6*x[idx]
    movsd   (%r8,%rdx,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0        # 6*x

    # i-1
    testq   %r11, %r11
    je      .L_ax0_im1_no
    leaq    -1(%r11), %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax0_im1_no:
    # i+1
    movq    %rbx, %rax
    decq    %rax
    cmpq    %rax, %r11
    jge     .L_ax0_ip1_no
    leaq    1(%r11), %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax0_ip1_no:
    # j-1
    testq   %r10, %r10
    je      .L_ax0_jm1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    -1(%r10), %rsi
    addq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax0_jm1_no:
    # j+1
    movq    %r12, %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     .L_ax0_jp1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    1(%r10), %rsi
    addq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax0_jp1_no:
    # k-1
    testq   %r9, %r9
    je      .L_ax0_km1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    leaq    -1(%r9), %rsi
    addq    %rsi, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax0_km1_no:
    # k+1
    movq    %r13, %rax
    decq    %rax
    cmpq    %rax, %r9
    jge     .L_ax0_kp1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    leaq    1(%r9), %rsi
    addq    %rsi, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax0_kp1_no:

    movsd   %xmm0, (%rsi,%rdx,8)   # Ap[idx] = result
    incq    %rcx
    jmp     .L_ax0_loop
.L_ax0_done:

    # r = b - Ap
    xorl    %ecx, %ecx
    movq    -8(%rbp), %r14
.L_r0_init_loop:
    cmpq    %r14, %rcx
    jge     .L_r0_init_done
    movsd   (%r15,%rcx,8), %xmm0
    movsd   (%rsi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_r0_init_loop
.L_r0_init_done:

    # r·r
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr0_loop:
    cmpq    %r14, %rcx
    jge     .L_rr0_done
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr0_loop
.L_rr0_done:
    jmp     .L_return

.L_has_iters:
    # ------------------------------------------------------------------
    # Compute Ap = A*x
    xorl    %ecx, %ecx          # index
    movq    -8(%rbp), %r14      # S
.L_ax_loop:
    cmpq    %r14, %rcx
    jge     .L_ax_done

    movq    %rcx, %rax
    xorl    %edx, %edx
    divq    %r13            # nz
    movq    %rdx, %r9       # k
    xorl    %edx, %edx
    divq    %r12            # ny
    movq    %rdx, %r10      # j
    movq    %rax, %r11      # i

    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movq    %rax, %rdx      # idx

    movsd   (%r8,%rdx,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0

    testq   %r11, %r11
    je      .L_ax_im1_no
    leaq    -1(%r11), %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_im1_no:
    movq    %rbx, %rax
    decq    %rax
    cmpq    %rax, %r11
    jge     .L_ax_ip1_no
    leaq    1(%r11), %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_ip1_no:
    testq   %r10, %r10
    je      .L_ax_jm1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    -1(%r10), %rsi
    addq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_jm1_no:
    movq    %r12, %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     .L_ax_jp1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    1(%r10), %rsi
    addq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_jp1_no:
    testq   %r9, %r9
    je      .L_ax_km1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    leaq    -1(%r9), %rsi
    addq    %rsi, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_km1_no:
    movq    %r13, %rax
    decq    %rax
    cmpq    %rax, %r9
    jge     .L_ax_kp1_no
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r13, %rax
    leaq    1(%r9), %rsi
    addq    %rsi, %rax
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_kp1_no:

    movsd   %xmm0, (%rsi,%rdx,8)
    incq    %rcx
    jmp     .L_ax_loop
.L_ax_done:

    # r = b - Ap
    xorl    %ecx, %ecx
.L_r_init_loop:
    cmpq    %r14, %rcx
    jge     .L_r_init_done
    movsd   (%r15,%rcx,8), %xmm0
    movsd   (%rsi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_r_init_loop
.L_r_init_done:

    # p = r
    xorl    %ecx, %ecx
.L_p_init_loop:
    cmpq    %r14, %rcx
    jge     .L_p_init_done
    movsd   (%rdi,%rcx,8), %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_p_init_loop
.L_p_init_done:

    # r0 = r·r
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr_init_loop:
    cmpq    %r14, %rcx
    jge     .L_rr_init_done
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr_init_loop
.L_rr_init_done:
    movsd   %xmm0, -16(%rbp)   # r0

    # If r0 == 0, return 0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .L_return_zero

    # Main iteration loop
    movq    %r14, %rcx        # iters
.L_iter_loop:
    testq   %rcx, %rcx
    jle     .L_done

    # Compute Ap = A*p
    xorl    %edx, %edx
.L_ap_loop:
    cmpq    %r14, %rdx
    jge     .L_ap_done

    movq    %rdx, %rax
    xorl    %r8d, %r8d
    divq    %r13          # nz
    movq    %rax, %r9     # quotient
    movq    %rdx, %r10    # k
    movq    %r9, %rax
    xorl    %r8d, %r8d
    divq    %r12          # ny
    movq    %rdx, %r8     # j
    movq    %rax, %r9     # i

    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movq    %rax, %r10    # idx

    movsd   (%r11,%r10,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0

    testq   %r9, %r9
    je      .L_ap_im1no
    leaq    -1(%r9), %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_im1no:
    movq    %rbx, %rax
    decq    %rax
    cmpq    %rax, %r9
    jge     .L_ap_ip1no
    leaq    1(%r9), %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_ip1no:
    testq   %r8, %r8
    je      .L_ap_jm1no
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    -1(%r8), %rsi
    addq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_jm1no:
    movq    %r12, %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     .L_ap_jp1no
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    1(%r8), %rsi
    addq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_jp1no:
    testq   %r10, %r10
    je      .L_ap_km1no
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    leaq    -1(%r10), %rsi
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_km1no:
    movq    %r13, %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     .L_ap_kp1no
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    leaq    1(%r10), %rsi
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_kp1no:

    movsd   %xmm0, (%rsi,%r10,8)
    incq    %rdx
    jmp     .L_ap_loop
.L_ap_done:

    # pAp = p·Ap
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_pap_loop:
    cmpq    %r14, %rcx
    jge     .L_pap_done
    movsd   (%r11,%rcx,8), %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_pap_loop
.L_pap_done:

    # alpha = r0 / pAp
    movsd   -16(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -24(%rbp)   # alpha

    # x += alpha * p
    xorl    %ecx, %ecx
.L_x_update_loop:
    cmpq    %r14, %rcx
    jge     .L_x_update_done
    movsd   (%r8,%rcx,8), %xmm0
    movsd   -24(%rbp), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .L_x_update_loop
.L_x_update_done:

    # r -= alpha * Ap
    xorl    %ecx, %ecx
.L_r_update_loop:
    cmpq    %r14, %rcx
    jge     .L_r_update_done
    movsd   (%rdi,%rcx,8), %xmm0
    movsd   -24(%rbp), %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_r_update_loop
.L_r_update_done:

    # new_rr = r·r
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr_new_loop:
    cmpq    %r14, %rcx
    jge     .L_rr_new_done
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr_new_loop
.L_rr_new_done:
    movsd   %xmm0, -32(%rbp)   # new_rr

    # beta = new_rr / r0
    movsd   -16(%rbp), %xmm1
    movsd   -32(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -40(%rbp)   # beta

    # p = r + beta * p
    xorl    %ecx, %ecx
.L_p_update_loop:
    cmpq    %r14, %rcx
    jge     .L_p_update_done
    movsd   (%rdi,%rcx,8), %xmm0
    movsd   -40(%rbp), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_p_update_loop
.L_p_update_done:

    # r0 = new_rr
    movsd   -32(%rbp), %xmm0
    movsd   %xmm0, -16(%rbp)

    decq    %rcx                # decrement iteration counter
    jmp     .L_iter_loop

.L_done:
    movsd   -16(%rbp), %xmm0    # return final r.r
    jmp     .L_return

.L_return_zero:
    xorpd   %xmm0, %xmm0
.L_return:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size cg, .-cg
