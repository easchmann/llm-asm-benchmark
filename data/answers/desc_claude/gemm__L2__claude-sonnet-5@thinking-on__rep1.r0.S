.text
.globl gemm
.type gemm, @function
gemm:
    # SysV AMD64:
    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14        # r14 = ni
    mov %rsi, %r15        # r15 = nj
    mov %rdx, %rbx        # rbx = nk

    mov %r15, %r12
    shl $3, %r12           # r12 = nj*8 = row stride for C and B (in bytes)

    mov %rbx, %r13
    shl $3, %r13           # r13 = nk*8 = row stride for A (in bytes)

    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast to 4 doubles

    xor %r10, %r10         # i = 0
.i_loop:
    cmp %r14, %r10
    jge .i_done

    # ---- scale row i of C by beta ----
    xor %r11, %r11         # j = 0
.scale_vec:
    lea 4(%r11), %rax
    cmp %r15, %rax
    jg .scale_tail
    vmovupd (%rcx,%r11,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    add $4, %r11
    jmp .scale_vec
.scale_tail:
    cmp %r15, %r11
    jge .scale_done
    vmovsd (%rcx,%r11,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%r11,8)
    inc %r11
    jmp .scale_tail
.scale_done:

    # ---- accumulate alpha * A[i,k] * B[k,:] into row i of C ----
    xor %rdx, %rdx          # k = 0
    mov %r9, %rsi            # rowB = B
.k_loop:
    cmp %rbx, %rdx
    jge .k_done

    vmovsd (%r8,%rdx,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5      # xmm5 = alpha * A[i,k]
    vbroadcastsd %xmm5, %ymm5        # ymm5 = that value broadcast to 4 doubles

    xor %r11, %r11
.acc_vec:
    lea 4(%r11), %rax
    cmp %r15, %rax
    jg .acc_tail
    vmovupd (%rcx,%r11,8), %ymm6
    vmovupd (%rsi,%r11,8), %ymm7
    vmulpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r11,8)
    add $4, %r11
    jmp .acc_vec
.acc_tail:
    cmp %r15, %r11
    jge .acc_done
    vmovsd (%rcx,%r11,8), %xmm6
    vmovsd (%rsi,%r11,8), %xmm7
    vmulsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%rcx,%r11,8)
    inc %r11
    jmp .acc_tail
.acc_done:

    add %r12, %rsi           # rowB += nj*8
    inc %rdx
    jmp .k_loop
.k_done:

    add %r12, %rcx            # rowC += nj*8
    add %r13, %r8              # rowA += nk*8
    inc %r10
    jmp .i_loop
.i_done:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size gemm, .-gemm
