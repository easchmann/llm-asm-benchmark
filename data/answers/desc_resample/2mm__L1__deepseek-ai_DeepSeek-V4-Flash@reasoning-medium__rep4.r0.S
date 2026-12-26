.section .note.GNU-stack,"",@progbits
.text
.globl mm2
mm2:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load arguments from stack after pushes
    movq 56(%rsp), %r8   // tmp
    movq 64(%rsp), %r9   // A
    movq 72(%rsp), %r10  // B
    movq 80(%rsp), %r11  // C
    movq 88(%rsp), %rbx  // D

    // Save alpha, beta in callee‑safe XMM registers
    vmovapd %xmm0, %xmm14   // alpha
    vmovapd %xmm1, %xmm15   // beta

    // Move integer dimensions to callee‑saved registers
    movq %rdi, %r12   // ni
    movq %rsi, %r13   // nj
    movq %rdx, %r14   // nk
    movq %rcx, %r15   // nl

    // ---------- Compute tmp = alpha * (A * B) ----------
    xorl %edi, %edi             // i = 0
.Ltmp_i_loop:
    cmpq %r12, %rdi
    jge .Ltmp_i_done

    // A_row = A + i*nk
    movq %r9, %rax
    imulq %r14, %rdi, %rcx
    leaq (%rax,%rcx,8), %rsi    // A_row

    // tmp_row = tmp + i*nj
    movq %r8, %rax
    imulq %r13, %rdi, %rcx
    leaq (%rax,%rcx,8), %rdx    // tmp_row

    xorl %ebp, %ebp             // j = 0
.Ltmp_j_loop:
    cmpq %r13, %rbp
    jge .Ltmp_j_done

    // If j+4 <= nj, vector path
    leaq 4(%rbp), %rax
    cmpq %r13, %rax
    jg .Ltmp_j_scalar

    // -- Vector (4 doubles) --
    vxorpd %ymm0, %ymm0, %ymm0  // accumulator = 0
    xorl %ecx, %ecx             // k = 0
.Ltmp_k_vec:
    cmpq %r14, %rcx
    jge .Ltmp_k_vec_end

    // a = A_row[k]
    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    // b = B[k][j..j+3]
    movq %r10, %rax
    imulq %r13, %rcx, %rax
    addq %rbp, %rax
    leaq (%r10,%rax,8), %rax
    vmovupd (%rax), %ymm2

    // acc += a * b
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %rcx
    jmp .Ltmp_k_vec
.Ltmp_k_vec_end:
    // acc *= alpha
    vbroadcastsd %xmm14, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rbp,8)

    addq $4, %rbp
    jmp .Ltmp_j_loop

    // -- Scalar (single double) --
.Ltmp_j_scalar:
    vxorpd %xmm0, %xmm0, %xmm0  // sum = 0
    xorl %ecx, %ecx
.Ltmp_k_scalar:
    cmpq %r14, %rcx
    jge .Ltmp_k_scalar_end

    vmovsd (%rsi,%rcx,8), %xmm1     // A[i][k]
    movq %r10, %rax
    imulq %r13, %rcx, %rax
    addq %rbp, %rax
    vmovsd (%r10,%rax,8), %xmm2     // B[k][j]
    vmulsd %xmm2, %xmm1, %xmm1      // xmm1 = A[i][k] * B[k][j]
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .Ltmp_k_scalar
.Ltmp_k_scalar_end:
    vmulsd %xmm14, %xmm0, %xmm0     // sum *= alpha
    vmovsd %xmm0, (%rdx,%rbp,8)     // tmp[i][j] = sum

    incq %rbp
    jmp .Ltmp_j_loop

.Ltmp_j_done:
    incq %rdi
    jmp .Ltmp_i_loop
.Ltmp_i_done:

    // ---------- Update D = beta*D + tmp * C ----------
    xorl %edi, %edi                 // i = 0
.LD_i_loop:
    cmpq %r12, %rdi
    jge .LD_i_done

    // tmp_row = tmp + i*nj
    movq %r8, %rax
    imulq %r13, %rdi, %rcx
    leaq (%rax,%rcx,8), %rsi        // tmp_row

    // D_row = D + i*nl
    movq %rbx, %rax
    imulq %r15, %rdi, %rcx
    leaq (%rax,%rcx,8), %rdx        // D_row

    xorl %ebp, %ebp                 // j = 0
.LD_j_loop:
    cmpq %r15, %rbp
    jge .LD_j_done

    leaq 4(%rbp), %rax
    cmpq %r15, %rax
    jg .LD_j_scalar

    // -- Vector (4 doubles) --
    vxorpd %ymm0, %ymm0, %ymm0      // accumulator = 0
    xorl %ecx, %ecx                 // k = 0
.LD_k_vec:
    cmpq %r13, %rcx                 // nj
    jge .LD_k_vec_end

    // t = tmp[i][k]
    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    // c = C[k][j..j+3]
    movq %r11, %rax
    imulq %r15, %rcx, %rax
    addq %rbp, %rax
    leaq (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm2

    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %rcx
    jmp .LD_k_vec
.LD_k_vec_end:
    // result = sum_k + beta * D[i][j..j+3]
    vmovupd (%rdx,%rbp,8), %ymm1   // D[i][j..j+3]
    vbroadcastsd %xmm15, %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rbp,8)

    addq $4, %rbp
    jmp .LD_j_loop

    // -- Scalar --
.LD_j_scalar:
    vxorpd %xmm0, %xmm0, %xmm0      // sum = 0
    xorl %ecx, %ecx
.LD_k_scalar:
    cmpq %r13, %rcx
    jge .LD_k_scalar_end

    vmovsd (%rsi,%rcx,8), %xmm1     // tmp[i][k]
    movq %r11, %rax
    imulq %r15, %rcx, %rax
    addq %rbp, %rax
    vmovsd (%r11,%rax,8), %xmm2     // C[k][j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .LD_k_scalar
.LD_k_scalar_end:
    vmovsd (%rdx,%rbp,8), %xmm1     // D[i][j]
    vmulsd %xmm15, %xmm1, %xmm1     // beta * D[i][j]
    vaddsd %xmm0, %xmm1, %xmm0      // + sum
    vmovsd %xmm0, (%rdx,%rbp,8)

    incq %rbp
    jmp .LD_j_loop

.LD_j_done:
    incq %rdi
    jmp .LD_i_loop
.LD_i_done:

    // Restore callee‑saved registers and return
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
