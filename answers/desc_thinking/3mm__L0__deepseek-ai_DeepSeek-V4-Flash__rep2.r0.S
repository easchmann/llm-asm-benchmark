.text
.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    // Arguments:
    // rdi = ni
    // rsi = nj
    // rdx = nk
    // rcx = nl
    // r8  = nm
    // r9  = E

    // Move later arguments on stack:
    // 16(%rbp) = A
    // 24(%rbp) = B
    // 32(%rbp) = F
    // 40(%rbp) = C
    // 48(%rbp) = D
    // 56(%rbp) = G

    movq %rdi, %r12          // r12 = ni
    movq %rsi, %r13          // r13 = nj
    movq %rdx, %r14          // r14 = nk
    movq %rcx, %r15          // r15 = nl
    // r8 remains nm

    movq 16(%rbp), %rax      // rax = A
    movq 24(%rbp), %rbx      // rbx = B
    movq 32(%rbp), %r10      // r10 = F
    movq 40(%rbp), %r11      // r11 = C
    movq 48(%rbp), %rdx      // rdx = D
    movq 56(%rbp), %rcx      // rcx = G

    // Store values we need across calls to stack:
    pushq %rcx               // G
    pushq %rdx               // D
    pushq %r11               // C
    pushq %r10               // F
    pushq %rbx               // B
    pushq %rax               // A

    // ============================
    // First loop: Compute E = A*B
    // E is ni x nj
    // ============================
    xorl %ebx, %ebx          // i = 0
.L_loop_E_i:
    cmpq %r12, %rbx
    jge .L_loop_E_done
    xorl %ecx, %ecx          // j = 0
.L_loop_E_j:
    cmpq %r13, %rcx
    jge .L_loop_E_j_done
    
    // E[i*nj + j] = 0
    imulq %r13, %rbx, %rsi
    addq %rcx, %rsi
    // rsi = i*nj + j
    vxorpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, (%r9, %rsi, 8)  // store 0.0
    
    // Sum over k
    xorl %edx, %edx          // k = 0
    // A offset = i*nk + k
    // B offset = k*nj + j
    movq %rbx, %r8           // r8 = i
    imulq %r14, %r8          // r8 = i*nk
    movq %rcx, %r9          // r9 = j (will be used as B column)
    vxorpd %ymm1, %ymm1, %ymm1  // sum = 0
.L_loop_E_k:
    cmpq %r14, %rdx
    jge .L_loop_E_k_done
    // load A[i*nk + k]
    movq %r8, %rax
    addq %rdx, %rax
    // rax = index for A
    vmovsd (%rsi, %rax, 8), %xmm2
    // load B[k*nj + j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%rbx, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .L_loop_E_k
.L_loop_E_k_done:
    // store sum to E[i*nj + j]
    movq %r9, %rax
    imulq %r13, %rbx, %rsi
    addq %rcx, %rsi
    vmovsd %xmm1, (%r9, %rsi, 8)
    incq %rcx              // j++
    jmp .L_loop_E_j
.L_loop_E_j_done:
    incq %rbx              // i++
    jmp .L_loop_E_i
.L_loop_E_done:

    // ============================
    // Second loop: Compute F = C*D
    // F is nj x nl
    // ============================
    xorl %ebx, %ebx          // i = 0
.L_loop_F_i:
    cmpq %r13, %rbx
    jge .L_loop_F_done
    xorl %ecx, %ecx          // j = 0
.L_loop_F_j:
    cmpq %r15, %rcx
    jge .L_loop_F_j_done
    // F[i*nl + j] = 0
    imulq %r15, %rbx, %rsi
    addq %rcx, %rsi
    vxorpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, (%r10, %rsi, 8)
    
    xorl %edx, %edx          // k = 0
    // C offset = i*nm + k
    movq %rbx, %r8
    imulq %r8, %r8, %r8     // i*nm  (note: nm is r8 original? we already moved, but we'll reload)
    // Better to reload nm: (it's in r8 original but we overwrote; keep in stack)
    // We'll just compute from original r8 before clobber - we saved separately
    movq %r8, -8(%rbp)      // save nm
    imulq -8(%rbp), %rbx, %r8
    vxorpd %ymm1, %ymm1, %ymm1
.L_loop_F_k:
    cmpq -8(%rbp), %rdx
    jge .L_loop_F_k_done
    // load C[i*nm + k]
    movq %r8, %rax
    addq %rdx, %rax
    vmovsd (%r11, %rax, 8), %xmm2
    // load D[k*nl + j]
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    vmovsd (%rdx, %rax, 8), %xmm3   // note: rdx holds D pointer, but clobbered? Use saved pointer
    // better: D is on stack offset 16(%rbp) after pushes, so use that
    // Actually from earlier pushes:
    // 16(%rbp) = original A
    // 24(%rbp) = original B
    // 32(%rbp) = original F
    // 40(%rbp) = original C
    // 48(%rbp) = original D
    // 56(%rbp) = original G
    // We'll just reload D from stack if needed
    // For simplicity, we'll recompute the D pointer each loop
    // (optimization omitted for clarity)
    
    // Actually easier: use the saved pointers on stack
    movq 48(%rbp), %rax      // D
    pushq %rax
    popq %rsi                // rsi = D
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    vmovsd (%rsi, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .L_loop_F_k
.L_loop_F_k_done:
    // store to F[i*nl + j]
    movq %r10, %rsi
    imulq %r15, %rbx, %rax
    addq %rcx, %rax
    vmovsd %xmm1, (%rsi, %rax, 8)
    incq %rcx
    jmp .L_loop_F_j
.L_loop_F_j_done:
    incq %rbx
    jmp .L_loop_F_i
.L_loop_F_done:

    // ============================
    // Third loop: Compute G = E*F
    // G is ni x nl
    // ============================
    xorl %ebx, %ebx          // i = 0
.L_loop_G_i:
    cmpq %r12, %rbx
    jge .L_loop_G_done
    xorl %ecx, %ecx          // j = 0
.L_loop_G_j:
    cmpq %r15, %rcx
    jge .L_loop_G_j_done
    // G[i*nl + j] = 0
    movq %rcx, %rsi
    imulq %r15, %rbx, %rax
    addq %rcx, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, (%rcx, %rax, 8)   // use G pointer from stack

    xorl %edx, %edx          // k = 0
    // E offset = i*nj + k
    movq %rbx, %r8
    imulq %r13, %r8
    // F offset = k*nl + j
    // we'll sum in ymm1
    vxorpd %ymm1, %ymm1, %ymm1
.L_loop_G_k:
    cmpq %r13, %rdx
    jge .L_loop_G_k_done
    // load E[i*nj + k]
    movq %r8, %rax
    addq %rdx, %rax
    vmovsd (%r9, %rax, 8), %xmm2    // r9 was E
    // load F[k*nl + j]
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    vmovsd (%r10, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .L_loop_G_k
.L_loop_G_k_done:
    // store to G[i*nl + j]
    movq %rcx, %rsi
    imulq %r15, %rbx, %rax
    addq %rcx, %rax
    movq 56(%rbp), %rdx     // get G pointer
    vmovsd %xmm1, (%rdx, %rax, 8)
    incq %rcx
    jmp .L_loop_G_j
.L_loop_G_j_done:
    incq %rbx
    jmp .L_loop_G_i
.L_loop_G_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
