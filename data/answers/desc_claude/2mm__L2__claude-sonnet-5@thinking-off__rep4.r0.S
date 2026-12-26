.text
.globl mm2
.type mm2,@function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV ABI:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D   (rsp+0 = return address at entry)

mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes = 48 bytes pushed so far.
    # Original stack args (relative to original rsp at entry, before pushes):
    #   B at orig_rsp+8, C at orig_rsp+16, D at orig_rsp+24
    # Now current rsp = orig_rsp - 48
    # So B is at current_rsp + 48 + 8 = current_rsp+56
    #    C is at current_rsp + 48 + 16 = current_rsp+64
    #    D is at current_rsp + 48 + 24 = current_rsp+72
    mov 56(%rsp), %r10     # B pointer
    mov 64(%rsp), %r11     # C pointer
    mov 72(%rsp), %rbx     # D pointer

    # Reassign long-lived values into callee-saved regs we've saved:
    # ni -> r12, nj -> r13, nk -> r14, nl -> r15
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15

    # tmp -> rbp (callee-saved, saved above), A -> keep in r9, B -> r10, C -> r11, D -> rbx
    mov %r8, %rbp

    # Need stack space for alpha/beta (doubles) since we'll call no functions,
    # xmm0/xmm1 survive across our loops fine as long as we don't clobber them;
    # but we need them in every iteration's scalar ops, so just keep them in xmm0/xmm1
    # (no function calls happen, so they remain valid throughout).

    # ---------------------------------------------------------------
    # Phase 1: tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    # ---------------------------------------------------------------
    xor %rax, %rax              # i = 0
.p1_i_loop:
    cmp %r12, %rax
    jge .p1_done

    # rowA = A + i*nk*8   (use rcx as scratch pointer holder)
    mov %rax, %rcx
    imul %r14, %rcx
    lea (%r9,%rcx,8), %rcx       # rcx = A + i*nk*8  == pointer to A row i

    # rowTmp = tmp + i*nj*8
    mov %rax, %rdx
    imul %r13, %rdx
    lea (%rbp,%rdx,8), %rdx      # rdx = tmp + i*nj*8

    xor %rsi, %rsi               # j = 0 (rsi free to reuse now, nj already saved in r13)
.p1_j_loop:
    cmp %r13, %rsi
    jge .p1_i_next

    xorpd %xmm2, %xmm2           # sum = 0.0
    xor %r8, %r8                 # k = 0 (r8 free now, tmp ptr saved in rbp)

.p1_k_loop:
    cmp %r14, %r8
    jge .p1_k_done

    movsd (%rcx,%r8,8), %xmm3        # A[i*nk + k]
    # B[k*nj + j] : address = B + (k*nj + j)*8 = r10 + k*nj*8 + j*8
    mov %r8, %rdi
    imul %r13, %rdi
    add %rsi, %rdi
    movsd (%r10,%rdi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %r8
    jmp .p1_k_loop

.p1_k_done:
    mulsd %xmm0, %xmm2               # sum *= alpha
    movsd %xmm2, (%rdx,%rsi,8)       # tmp[i*nj+j] = sum
    inc %rsi
    jmp .p1_j_loop

.p1_i_next:
    inc %rax
    jmp .p1_i_loop
.p1_done:

    # ---------------------------------------------------------------
    # Phase 2: D[i*nl+l] = beta*D[i*nl+l] + sum_j tmp[i*nj+j] * C[j*nl+l]
    # ---------------------------------------------------------------
    xor %rax, %rax               # i = 0
.p2_i_loop:
    cmp %r12, %rax
    jge .p2_done

    # rowTmp = tmp + i*nj*8
    mov %rax, %rcx
    imul %r13, %rcx
    lea (%rbp,%rcx,8), %rcx       # rcx = tmp + i*nj*8

    # rowD = D + i*nl*8
    mov %rax, %rdx
    imul %r15, %rdx
    lea (%rbx,%rdx,8), %rdx       # rdx = D + i*nl*8

    xor %rsi, %rsi                # l = 0
.p2_l_loop:
    cmp %r15, %rsi
    jge .p2_i_next

    xorpd %xmm2, %xmm2            # sum = 0.0
    xor %r8, %r8                  # j = 0

.p2_j_loop:
    cmp %r13, %r8
    jge .p2_j_done

    movsd (%rcx,%r8,8), %xmm3         # tmp[i*nj + j]
    # C[j*nl + l] : address = C + (j*nl + l)*8 = r11 + j*nl*8 + l*8
    mov %r8, %rdi
    imul %r15, %rdi
    add %rsi, %rdi
    movsd (%r11,%rdi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %r8
    jmp .p2_j_loop

.p2_j_done:
    # D[i*nl+l] = beta * D[i*nl+l] + sum
    movsd (%rdx,%rsi,8), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, (%rdx,%rsi,8)
    inc %rsi
    jmp .p2_l_loop

.p2_i_next:
    inc %rax
    jmp .p2_i_loop
.p2_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
