# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D   (at entry, before any pushes)

.text
.globl mm2
.type mm2, @function

mm2:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # 6 pushes (48 bytes) + saved return address (8 bytes) = 56
    movq 56(%rsp), %rbx    # B
    movq 64(%rsp), %r12    # C
    movq 72(%rsp), %r13    # D

    movq %rdi, %r14        # ni
    movq %rsi, %r15        # nj
    movq %rdx, %rbp        # nk
    # nl currently in rcx; save to stack slot since rcx is needed as scratch
    sub $32, %rsp
    movq  %rcx, 0(%rsp)    # nl
    movsd %xmm0, 8(%rsp)   # alpha
    movsd %xmm1, 16(%rsp)  # beta
    # 24(%rsp) unused padding

    # r8 = tmp, r9 = A (unchanged)

    # ---------------- Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------------
    xorq %r10, %r10                     # i = 0
.p1_i_loop:
    cmpq %r14, %r10
    jge .p1_done

    # tmp_row = tmp + i*nj ; A_row = A + i*nk
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %r11             # r11 = tmp_row

    movq %r10, %rax
    imulq %rbp, %rax
    leaq (%r9,%rax,8), %rsi             # rsi = A_row  (rsi free: nj already saved in r15)

    # zero tmp_row[0..nj-1]
    pxor %xmm2, %xmm2
    xorq %rcx, %rcx
.p1_zero_loop:
    cmpq %r15, %rcx
    jge .p1_zero_done
    movsd %xmm2, (%r11,%rcx,8)
    incq %rcx
    jmp .p1_zero_loop
.p1_zero_done:

    # for k in 0..nk-1
    xorq %rdx, %rdx                     # k = 0
.p1_k_loop:
    cmpq %rbp, %rdx
    jge .p1_k_done

    movsd (%rsi,%rdx,8), %xmm3          # a = A_row[k]

    movq %rdx, %rax
    imulq %r15, %rax                    # k*nj
    leaq (%rbx,%rax,8), %rdi            # B_row = B + k*nj   (rdi free: rsi used for A_row)

    xorq %rcx, %rcx                     # j = 0
.p1_j_loop:
    cmpq %r15, %rcx
    jge .p1_j_done
    movsd (%r11,%rcx,8), %xmm4          # tmp_row[j]
    movsd (%rdi,%rcx,8), %xmm5          # B_row[j]
    mulsd %xmm3, %xmm5                  # a * B_row[j]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r11,%rcx,8)
    incq %rcx
    jmp .p1_j_loop
.p1_j_done:

    incq %rdx
    jmp .p1_k_loop
.p1_k_done:

    # scale tmp_row by alpha
    movsd 8(%rsp), %xmm6                # alpha
    xorq %rcx, %rcx
.p1_scale_loop:
    cmpq %r15, %rcx
    jge .p1_scale_done
    movsd (%r11,%rcx,8), %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, (%r11,%rcx,8)
    incq %rcx
    jmp .p1_scale_loop
.p1_scale_done:

    incq %r10
    jmp .p1_i_loop
.p1_done:

    # ---------------- Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----------------
    movq 0(%rsp), %r9                   # nl  (A no longer needed, reuse r9)
    movsd 16(%rsp), %xmm6               # beta

    xorq %r10, %r10                     # i = 0
.p2_i_loop:
    cmpq %r14, %r10
    jge .p2_done

    # tmp_row = tmp + i*nj ; D_row = D + i*nl
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %r11             # r11 = tmp_row

    movq %r10, %rax
    imulq %r9, %rax
    leaq (%r13,%rax,8), %rsi            # rsi = D_row

    # scale D_row by beta first: D_row[j] = beta * D_row[j]
    xorq %rcx, %rcx
.p2_beta_loop:
    cmpq %r9, %rcx
    jge .p2_beta_done
    movsd (%rsi,%rcx,8), %xmm4
    mulsd %xmm6, %xmm4
    movsd %xmm4, (%rsi,%rcx,8)
    incq %rcx
    jmp .p2_beta_loop
.p2_beta_done:

    # for k in 0..nj-1 (tmp has nj columns = contraction dim here)
    xorq %rdx, %rdx                     # k = 0
.p2_k_loop:
    cmpq %r15, %rdx
    jge .p2_k_done

    movsd (%r11,%rdx,8), %xmm3          # t = tmp_row[k]

    movq %rdx, %rax
    imulq %r9, %rax                     # k*nl
    leaq (%r12,%rax,8), %rdi            # C_row = C + k*nl

    xorq %rcx, %rcx                     # j = 0
.p2_j_loop:
    cmpq %r9, %rcx
    jge .p2_j_done
    movsd (%rsi,%rcx,8), %xmm4          # D_row[j]
    movsd (%rdi,%rcx,8), %xmm5          # C_row[j]
    mulsd %xmm3, %xmm5                  # t * C_row[j]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rsi,%rcx,8)
    incq %rcx
    jmp .p2_j_loop
.p2_j_done:

    incq %rdx
    jmp .p2_k_loop
.p2_k_done:

    incq %r10
    jmp .p2_i_loop
.p2_done:

    add $32, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size mm2, .-mm2
