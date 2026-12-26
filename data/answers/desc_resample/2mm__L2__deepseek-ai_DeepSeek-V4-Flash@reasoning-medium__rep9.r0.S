    .text
    .globl mm2
mm2:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move dimensions to callee-saved registers
    movq %rdi, %r12      // ni
    movq %rsi, %r13      // nj
    movq %rdx, %r14      // nk
    movq %rcx, %r15      // nl

    // Move alpha, beta to volatile xmm registers we won't overwrite
    movsd %xmm0, %xmm8   // alpha
    movsd %xmm1, %xmm9   // beta

    // Keep tmp and A in callee-saved registers
    movq %r8, %rbp       // tmp
    movq %r9, %rbx       // A

    // Load B from stack (offset after 6 pushes)
    movq 56(%rsp), %rsi  // B

    // ------------------------------------------------------------------
    // Phase 1: tmp = alpha * A * B   (tmp is ni x nj)
    // ------------------------------------------------------------------
    movq $0, %r8         // i = 0
.L_i_loop1:
    cmpq %r12, %r8
    jge .L_end_phase1

    // a_row = A + i*nk
    movq %r8, %r9
    imulq %r14, %r9, %r9
    leaq (%rbx,%r9,8), %r9

    // tmp_row = tmp + i*nj
    movq %r8, %r10
    imulq %r13, %r10, %r10
    leaq (%rbp,%r10,8), %r10

    // stride = nj * 8 for B column jumps
    movq %r13, %rax
    shlq $3, %rax

    movq $0, %r11        // j = 0
.L_j_loop1:
    cmpq %r13, %r11
    jge .L_next_i1

    // sum = 0
    xorpd %xmm0, %xmm0

    // b_ptr = B + j
    movq %r11, %rdi
    leaq (%rsi,%rdi,8), %rdi

    // a_ptr = a_row
    movq %r9, %rdx

    movq $0, %rcx        // k = 0
.L_k_loop1:
    cmpq %r14, %rcx
    jge .L_store_tmp

    // sum += a_ptr[k] * b_ptr[k]
    movsd (%rdx), %xmm1
    mulsd (%rdi), %xmm1
    addsd %xmm1, %xmm0

    // increment pointers
    addq $8, %rdx        // a_ptr++
    addq %rax, %rdi      // b_ptr += stride
    incq %rcx
    jmp .L_k_loop1

.L_store_tmp:
    // tmp_row[j] = alpha * sum
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%r10,%r11,8)

    incq %r11
    jmp .L_j_loop1

.L_next_i1:
    incq %r8
    jmp .L_i_loop1

.L_end_phase1:

    // ------------------------------------------------------------------
    // Phase 2: D = tmp * C + beta * D   (D is ni x nl)
    // ------------------------------------------------------------------
    // Load C and D from stack
    movq 64(%rsp), %rdi  // C
    movq 72(%rsp), %rdx  // D

    // stride_nl = nl * 8 for C column jumps
    movq %r15, %r14
    shlq $3, %r14

    movq $0, %r8         // i = 0
.L_i_loop2:
    cmpq %r12, %r8
    jge .L_end_phase2

    // tmp_row = tmp + i*nj
    movq %r8, %r9
    imulq %r13, %r9, %r9
    leaq (%rbp,%r9,8), %r9

    // D_row = D + i*nl
    movq %r8, %r10
    imulq %r15, %r10, %r10
    leaq (%rdx,%r10,8), %r10

    movq $0, %r11        // l = 0
.L_l_loop2:
    cmpq %r15, %r11
    jge .L_next_i2

    // sum = 0
    xorpd %xmm0, %xmm0

    // c_ptr = C + l*8 (row 0 column l)
    movq %r11, %rcx
    leaq (%rdi,%rcx,8), %rcx

    // tmp_ptr = tmp_row
    movq %r9, %rax

    movq $0, %rsi        // j = 0
.L_j_loop2:
    cmpq %r13, %rsi
    jge .L_store_D

    // sum += tmp_row[j] * C[j*nl + l]
    movsd (%rax), %xmm1
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0

    // increment pointers
    addq $8, %rax        // tmp_ptr++
    addq %r14, %rcx      // c_ptr += stride_nl
    incq %rsi
    jmp .L_j_loop2

.L_store_D:
    // D[i*nl+l] = beta * D[i*nl+l] + sum
    movsd (%r10,%r11,8), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%r11,8)

    incq %r11
    jmp .L_l_loop2

.L_next_i2:
    incq %r8
    jmp .L_i_loop2

.L_end_phase2:

    // Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
