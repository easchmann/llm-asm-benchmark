.globl mm2
.text

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq   $8, %rsp

    # Save original arguments in callee-saved registers
    movq   %rdi, %rbx          # ni
    movq   %rsi, %r12          # nj
    movq   %rdx, %r13          # nk
    movq   %rcx, %r14          # nl
    movq   %r8, 0(%rsp)        # save tmp
    movq   %r9, 8(%rsp)        # save A

    # Load B, C, D from stack (after pushes: 56, 64, 72)
    movq   56(%rsp), %r10      # B
    movq   64(%rsp), %r11      # C
    movq   72(%rsp), %r15      # D

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    # rbx = ni, r12 = nj, r13 = nk, r14 = nl
    # rbp = i, rcx = k, rax = j
    # ------------------------------------------------------------------
    xorl   %ebp, %ebp          # i = 0
L_phase1_i:
    cmpq   %rbp, %rbx
    jle    L_phase1_done       # changed jge to jle (loop while i < ni)

    # compute tmp row pointer = tmp + i*(8*nj)
    movq   0(%rsp), %r8
    movq   %r8, %r9
    movq   %rbp, %rax
    imulq  %r12, %rax          # i * nj
    shlq   $3, %rax
    addq   %rax, %r9           # r9 = tmp row
    movq   %r9, %rsi           # save tmp row

    # compute A row pointer = A + i*(8*nk)
    movq   8(%rsp), %r8
    movq   %r8, %rdi
    movq   %rbp, %rax
    imulq  %r13, %rax          # i * nk
    shlq   $3, %rax
    addq   %rax, %rdi          # rdi = A row

    # Zero tmp row
    movq   %r12, %rax
    andq   $-4, %rax           # nj & ~3
    xorl   %ecx, %ecx
L_zero_loop:
    cmpq   %rax, %rcx
    jge    L_zero_tail
    vxorps %ymm4, %ymm4, %ymm4
    vmovups %ymm4, (%rsi,%rcx,8)
    addq   $4, %rcx
    jmp    L_zero_loop
L_zero_tail:
    cmpq   %r12, %rcx
    jge    L_zero_done
    vxorps %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi,%rcx,8)
    incq   %rcx
    jmp    L_zero_tail
L_zero_done:

    # k loop
    xorl   %ecx, %ecx          # k = 0
L_k_loop:
    cmpq   %r13, %rcx
    jge    L_k_done

    # load alpha * A[i][k]
    movsd  (%rdi,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2     # ymm2 = alpha * A[i][k] broadcast

    # B row pointer = B + k*(8*nj)
    movq   %r10, %r8
    movq   %rcx, %rax
    imulq  %r12, %rax          # k * nj
    shlq   $3, %rax
    addq   %rax, %r8           # r8 = B row

    # j vector loop
    movq   %r12, %rax
    andq   $-4, %rax
    xorl   %edx, %edx          # j = 0
L_j_vec:
    cmpq   %rax, %rdx
    jge    L_j_tail
    vmovupd (%r8,%rdx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%rsi,%rdx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)
    addq   $4, %rdx
    jmp    L_j_vec
L_j_tail:
    cmpq   %r12, %rdx
    jge    L_j_done
    vmovsd (%r8,%rdx,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vaddsd (%rsi,%rdx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rsi,%rdx,8)
    incq   %rdx
    jmp    L_j_tail
L_j_done:

    incq   %rcx                # k++
    jmp    L_k_loop
L_k_done:

    incq   %rbp                # i++
    jmp    L_phase1_i
L_phase1_done:

    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # rbx = ni, r12 = nj, r13 = nk, r14 = nl, r15 = D
    # rbp = i, rcx = j, rax = l
    # ------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    xorl   %ebp, %ebp          # i = 0
L_phase2_i:
    cmpq   %rbp, %rbx
    jle    L_done_all

    # tmp row pointer = tmp + i*(8*nj)
    movq   0(%rsp), %r8
    movq   %r8, %rsi
    movq   %rbp, %rax
    imulq  %r12, %rax          # i * nj
    shlq   $3, %rax
    addq   %rax, %rsi          # rsi = tmp row

    # D row pointer = D + i*(8*nl)
    movq   %r15, %rdi
    movq   %rbp, %rax
    imulq  %r14, %rax          # i * nl
    shlq   $3, %rax
    addq   %rax, %rdi          # rdi = D row

    # Scale D row by beta
    movq   %r14, %rax
    andq   $-4, %rax           # nl & ~3
    xorl   %ecx, %ecx
L_scale_D_vec:
    cmpq   %rax, %rcx
    jge    L_scale_D_tail
    vmovupd (%rdi,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rcx,8)
    addq   $4, %rcx
    jmp    L_scale_D_vec
L_scale_D_tail:
    cmpq   %r14, %rcx
    jge    L_scale_D_done
    vmovsd (%rdi,%rcx,8), %xmm4
    vmulpd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rcx,8)
    incq   %rcx
    jmp    L_scale_D_tail
L_scale_D_done:

    # j loop over tmp[i][j]
    xorl   %ecx, %ecx          # j = 0
L_j_phase2:
    cmpq   %r12, %rcx
    jge    L_j_done_phase2

    # load tmp[i][j] and broadcast
    movsd  (%rsi,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row pointer = C + j*(8*nl)
    movq   %r11, %r8
    movq   %rcx, %rax
    imulq  %r14, %rax          # j * nl
    shlq   $3, %rax
    addq   %rax, %r8           # r8 = C row

    # l vector loop
    movq   %r14, %rax
    andq   $-4, %rax
    xorl   %edx, %edx          # l = 0
L_l_vec:
    cmpq   %rax, %rdx
    jge    L_l_tail
    vmovupd (%r8,%rdx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%rdi,%rdx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    addq   $4, %rdx
    jmp    L_l_vec
L_l_tail:
    cmpq   %r14, %rdx
    jge    L_l_done
    vmovsd (%r8,%rdx,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vaddsd (%rdi,%rdx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rdx,8)
    incq   %rdx
    jmp    L_l_tail
L_l_done:

    incq   %rcx                # j++
    jmp    L_j_phase2
L_j_done_phase2:

    incq   %rbp                # i++
    jmp    L_phase2_i
L_done_all:

    vzeroupper
    addq   $8, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
