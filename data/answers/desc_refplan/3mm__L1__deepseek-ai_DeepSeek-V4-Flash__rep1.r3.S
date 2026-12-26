.globl mm3
.text

mm3:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               // align stack

    // After pushes: [rsp]=pad, then r15,r14,r13,r12,rbx,rbp saved
    // Original stack layout before prologue:
    // rsp+8: A, rsp+16: B, rsp+24: F, rsp+32: C, rsp+40: D, rsp+48: G
    // After 6 pushes + 1 sub (48+8=56 bytes), offsets become:
    // rsp+56: A, rsp+64: B, rsp+72: F, rsp+80: C, rsp+88: D, rsp+96: G

    // Save parameters in callee-saved
    movq %rdi, %r12             // ni
    movq %rsi, %r13             // nj
    movq %rdx, %r14             // nk
    movq %rcx, %r15             // nl
    movq %r8, %rbp              // nm
    movq %r9, %rbx              // E base

    // ============================================
    // Product 1: E = A * B  (ni x nj)
    // A: ni x nk, B: nk x nj
    // ============================================
    movq 56(%rsp), %r8          // A
    movq 64(%rsp), %r9          // B

    // Zero E (ni*nj) with scalar stores, ensure no overflow
    movq %r12, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rdi      // end pointer
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rsi
L_zero1:
    cmpq %rdi, %rsi
    jae L_zero1_done
    // vector store only if at least 32 bytes remain
    leaq 32(%rsi), %rax
    cmpq %rax, %rdi
    jb  L_zero1_scalar
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    jmp L_zero1
L_zero1_scalar:
    movq $0, (%rsi)
    addq $8, %rsi
    jmp L_zero1
L_zero1_done:

    // i loop for E
    xorl %r10d, %r10d           // i
L_row1:
    cmpq %r12, %r10
    jge L_row1_done

    // E_row = rbx + i*nj*8
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r11    // E row

    // A_row = r8 + i*nk*8
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%r8,%rax,8), %rcx     // A row

    // k loop
    xorl %edx, %edx             // k
L_k1:
    cmpq %r14, %rdx
    jge L_k1_done

    vbroadcastsd (%rcx,%rdx,8), %ymm0

    // vector part: j = 0, step 4
    movq %r13, %rax
    andq $-4, %rax              // jmax = q & ~3
    xorl %edi, %edi             // j
L_vec1:
    cmpq %rax, %rdi
    jge L_tail1
    vmovupd (%r11,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)
    addq $4, %rdi
    jmp L_vec1

L_tail1:
    cmpq %r13, %rdi
    jge L_next1
    vmovsd (%r11,%rdi,8), %xmm1
    vmovsd (%r9,%rdi,8), %xmm2
    vmovsd (%rcx,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdi,8)
    incq %rdi
    jmp L_tail1

L_next1:
    incq %rdx
    jmp L_k1

L_k1_done:
    incq %r10
    jmp L_row1
L_row1_done:

    // ============================================
    // Product 2: F = C * D  (nj x nl)
    // C: nj x nm, D: nm x nl
    // ============================================
    movq 72(%rsp), %rsi         // F
    movq 80(%rsp), %rdi         // C
    movq 88(%rsp), %rax         // D

    // Save F base in r8, C in r9, D in r11
    movq %rsi, %r8
    movq %rdi, %r9
    movq %rax, %r11

    // Zero F (nj*nl)
    movq %r13, %rax             // nj
    imulq %r15, %rax            // nl
    shlq $3, %rax
    leaq (%r8,%rax), %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rsi
L_zero2:
    cmpq %rdi, %rsi
    jae L_zero2_done
    leaq 32(%rsi), %rax
    cmpq %rax, %rdi
    jb  L_zero2_scalar
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    jmp L_zero2
L_zero2_scalar:
    movq $0, (%rsi)
    addq $8, %rsi
    jmp L_zero2
L_zero2_done:

    // i loop for F
    xorl %r10d, %r10d           // i
L_row2:
    cmpq %r13, %r10
    jge L_row2_done

    // F_row = r8 + i*nl*8
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %rsi     // F row

    // C_row = r9 + i*nm*8
    movq %r10, %rax
    imulq %rbp, %rax
    leaq (%r9,%rax,8), %rcx     // C row

    // k loop
    xorl %edx, %edx             // k
L_k2:
    cmpq %rbp, %rdx             // nm
    jge L_k2_done

    vbroadcastsd (%rcx,%rdx,8), %ymm0

    movq %r15, %rax
    andq $-4, %rax
    xorl %edi, %edi
L_vec2:
    cmpq %rax, %rdi
    jge L_tail2
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi,%rdi,8)
    addq $4, %rdi
    jmp L_vec2

L_tail2:
    cmpq %r15, %rdi
    jge L_next2
    vmovsd (%rsi,%rdi,8), %xmm1
    vmovsd (%r11,%rdi,8), %xmm2
    vmovsd (%rcx,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rdi,8)
    incq %rdi
    jmp L_tail2

L_next2:
    incq %rdx
    jmp L_k2

L_k2_done:
    incq %r10
    jmp L_row2
L_row2_done:

    // ============================================
    // Product 3: G = E * F  (ni x nl)
    // E: ni x nj, F: nj x nl
    // ============================================
    movq 96(%rsp), %rsi         // G
    movq %r8, %rdi              // F base
    movq %rbx, %rax             // E base

    // Save G in r8, F in r9, E in r11
    movq %rsi, %r8
    movq %rdi, %r9
    movq %rax, %r11

    // Zero G (ni*nl)
    movq %r12, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rsi
L_zero3:
    cmpq %rdi, %rsi
    jae L_zero3_done
    leaq 32(%rsi), %rax
    cmpq %rax, %rdi
    jb  L_zero3_scalar
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    jmp L_zero3
L_zero3_scalar:
    movq $0, (%rsi)
    addq $8, %rsi
    jmp L_zero3
L_zero3_done:

    // i loop for G
    xorl %r10d, %r10d           // i
L_row3:
    cmpq %r12, %r10
    jge L_row3_done

    // G_row = r8 + i*nl*8
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %rsi     // G row

    // E_row = r11 + i*nj*8
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%r11,%rax,8), %rcx    // E row

    // k loop
    xorl %edx, %edx             // k
L_k3:
    cmpq %r13, %rdx             // nj
    jge L_k3_done

    vbroadcastsd (%rcx,%rdx,8), %ymm0

    movq %r15, %rax
    andq $-4, %rax
    xorl %edi, %edi
L_vec3:
    cmpq %rax, %rdi
    jge L_tail3
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi,%rdi,8)
    addq $4, %rdi
    jmp L_vec3

L_tail3:
    cmpq %r15, %rdi
    jge L_next3
    vmovsd (%rsi,%rdi,8), %xmm1
    vmovsd (%r9,%rdi,8), %xmm2
    vmovsd (%rcx,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rdi,8)
    incq %rdi
    jmp L_tail3

L_next3:
    incq %rdx
    jmp L_k3

L_k3_done:
    incq %r10
    jmp L_row3
L_row3_done:

    // Cleanup
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
