    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack arguments after 6 pushes (48 bytes + return address):
    movq    56(%rsp), %r10          # r10 = B
    movq    64(%rsp), %r11          # r11 = C
    movq    72(%rsp), %r12          # r12 = D
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp
    # xmm0 = alpha, xmm1 = beta (both stay untouched throughout)

    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta in all lanes (phase 2)

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq    %r8,  %r13              # r13 = &tmp[i][0]
    movq    %r9,  %r14              # r14 = &A[i][0]
    movq    %rsi, %r9
    andq    $-4, %r9                # r9 = nj & -4 (vector bound)
    xorl    %ebx, %ebx              # i = 0

.Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp1_i_done

    # zero tmp row i (tmp contents are undefined)
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax              # j = 0
.Lp1_zv:
    cmpq    %r9, %rax
    jge     .Lp1_zs
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zv
.Lp1_zs:
    cmpq    %rsi, %rax
    jge     .Lp1_zd
    movsd   %xmm4, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lp1_zs
.Lp1_zd:

    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # r15 = &B[k][0]
.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_k_done

    movsd   (%r14,%rbp,8), %xmm2
    mulsd   %xmm0, %xmm2            # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax              # j = 0
.Lp1_jv:
    cmpq    %r9, %rax
    jge     .Lp1_js
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  (%r13,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_jv
.Lp1_js:
    cmpq    %rsi, %rax
    jge     .Lp1_j_done
    movsd   (%r15,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   (%r13,%rax,8), %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lp1_js
.Lp1_j_done:
    addq    $1, %rbp
    leaq    (%r15,%rsi,8), %r15     # next row of B (stride nj)
    jmp     .Lp1_k
.Lp1_k_done:
    addq    $1, %rbx
    leaq    (%r13,%rsi,8), %r13     # next row of tmp (stride nj)
    leaq    (%r14,%rdx,8), %r14     # next row of A (stride nk)
    jmp     .Lp1_i
.Lp1_i_done:

    # ---------------- Phase 2: D = beta * D + tmp * C ----------------
    movq    %rcx, %r9
    andq    $-4, %r9                # r9 = nl & -4 (vector bound)
    movq    %r8,  %r13              # r13 = &tmp[i][0]
    movq    %r12, %r14              # r14 = &D[i][0]
    xorl    %ebx, %ebx              # i = 0

.Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_i_done

    # scale D row i by beta
    xorl    %eax, %eax              # l = 0
.Lp2_sv:
    cmpq    %r9, %rax
    jge     .Lp2_ss
    vmulpd  (%r14,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_sv
.Lp2_ss:
    cmpq    %rcx, %rax
    jge     .Lp2_sd
    movsd   (%r14,%rax,8), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .Lp2_ss
.Lp2_sd:

    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # r15 = &C[j][0]
.Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_j_done

    vbroadcastsd (%r13,%rbp,8), %ymm2   # tmp[i][j] (xmm2 low lane = scalar form)

    xorl    %eax, %eax              # l = 0
.Lp2_lv:
    cmpq    %r9, %rax
    jge     .Lp2_ls
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  (%r14,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_lv
.Lp2_ls:
    cmpq    %rcx, %rax
    jge     .Lp2_l_done
    movsd   (%r15,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   (%r14,%rax,8), %xmm4
    movsd   %xmm4, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .Lp2_ls
.Lp2_l_done:
    addq    $1, %rbp
    leaq    (%r15,%rcx,8), %r15     # next row of C (stride nl)
    jmp     .Lp2_j
.Lp2_j_done:
    addq    $1, %rbx
    leaq    (%r13,%rsi,8), %r13     # next row of tmp (stride nj)
    leaq    (%r14,%rcx,8), %r14     # next row of D (stride nl)
    jmp     .Lp2_i
.Lp2_i_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
