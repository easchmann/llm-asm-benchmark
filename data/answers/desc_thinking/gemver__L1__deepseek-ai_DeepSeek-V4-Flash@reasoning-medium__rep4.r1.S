/* gemver implementation in x86-64 AT&T syntax */

.file "gemver.S"
.text
.globl gemver
.type gemver, @function

gemver:
    // Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Allocate space for local variables (alpha, beta)
    subq $16, %rsp
    // Store alpha and beta at the top of the allocated space
    movsd %xmm0, (%rsp)        // alpha
    movsd %xmm1, 8(%rsp)       // beta

    // Load stack arguments into callee-saved registers
    movq 16(%rbp), %r13        // w
    movq 24(%rbp), %r14        // x
    movq 32(%rbp), %r15        // y
    movq 40(%rbp), %rbx        // z

    // Move n to r12 (callee-saved)
    movq %rdi, %r12            // n

    // ------------------------------------------------------------------
    // 1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ------------------------------------------------------------------
    movq %rsi, %r10            // row_ptr = A
    xorq %rax, %rax            // i = 0
.L1_outer:
    cmpq %r12, %rax
    jge .L1_done

    // broadcast u1[i] and u2[i]
    vbroadcastsd (%rdx,%rax,8), %ymm2    // u1[i]
    vbroadcastsd (%r8,%rax,8), %ymm3     // u2[i]

    // inner loop over j
    xorl %r11d, %r11d         // j = 0
    // vector limit = n & ~3
    movq %r12, %rdi
    andq $-4, %rdi
    cmpq %rdi, %r11
    jge .L1_vec_done
.L1_vec:
    vmovupd (%rcx,%r11,8), %ymm4        // v1[j..j+3]
    vmovupd (%r9,%r11,8), %ymm5         // v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm6          // u1[i]*v1
    vmulpd %ymm3, %ymm5, %ymm7          // u2[i]*v2
    vaddpd %ymm6, %ymm7, %ymm7          // sum
    vmovupd (%r10,%r11,8), %ymm8        // A[i][j..j+3]
    vaddpd %ymm8, %ymm7, %ymm7
    vmovupd %ymm7, (%r10,%r11,8)
    addq $4, %r11
    cmpq %rdi, %r11
    jl .L1_vec
.L1_vec_done:

    // remainder
.L1_rem:
    cmpq %r12, %r11
    jge .L1_rem_done
    movsd (%rcx,%r11,8), %xmm4           // v1[j]
    movsd (%r9,%r11,8), %xmm5            // v2[j]
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    movsd (%r10,%r11,8), %xmm6           // A[i][j]
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r10,%r11,8)
    incq %r11
    jmp .L1_rem
.L1_rem_done:

    // next row
    leaq (%r10,%r12,8), %r10
    incq %rax
    jmp .L1_outer
.L1_done:

    // ------------------------------------------------------------------
    // 2) x[i] += beta * sum_j A[j][i]*y[j]   and then x[i] += z[i]
    //    combined into one loop
    // ------------------------------------------------------------------
    xorl %edi, %edi          // i = 0
.L2_outer:
    cmpq %r12, %rdi
    jge .L2_done

    // column base = A + i*8
    leaq (%rsi,%rdi,8), %r10
    movq %r15, %r11          // y_ptr = y
    xorl %r9d, %r9d          // j = 0
    vxorps %xmm0, %xmm0, %xmm0   // sum = 0.0

.L2_inner:
    cmpq %r12, %r9
    jge .L2_inner_done
    movsd (%r10), %xmm1
    mulsd (%r11), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r11
    leaq (%r10,%r12,8), %r10   // next column element (j+1, same i)
    incq %r9
    jmp .L2_inner
.L2_inner_done:

    // x[i] += beta * sum + z[i]
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1         // beta*sum
    movsd (%r14,%rdi,8), %xmm2 // x[i]
    addsd %xmm1, %xmm2
    addsd (%rbx,%rdi,8), %xmm2 // +z[i]
    movsd %xmm2, (%r14,%rdi,8)

    incq %rdi
    jmp .L2_outer
.L2_done:

    // ------------------------------------------------------------------
    // 3) w[i] += alpha * sum_j A[i][j]*x[j]
    // ------------------------------------------------------------------
    movq %rsi, %r10          // row_ptr = A
    xorl %eax, %eax          // i = 0
.L3_outer:
    cmpq %r12, %rax
    jge .L3_done

    // vector accumulator = 0
    vxorps %ymm0, %ymm0, %ymm0

    // inner vector loop
    xorl %r11d, %r11d        // j = 0
    movq %r12, %rdi
    andq $-4, %rdi           // n4 = n & ~3
    cmpq %rdi, %r11
    jge .L3_vec_done
.L3_vec:
    vmovupd (%r10,%r11,8), %ymm1        // A[i][j..j+3]
    vmovupd (%r14,%r11,8), %ymm2        // x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    addq $4, %r11
    cmpq %rdi, %r11
    jl .L3_vec
.L3_vec_done:

    // horizontal sum of ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vunpckhpd %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    // remainder scalar
.L3_rem:
    cmpq %r12, %r11
    jge .L3_rem_done
    vmovsd (%r10,%r11,8), %xmm1
    vmovsd (%r14,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .L3_rem
.L3_rem_done:

    // w[i] += alpha * sum
    movsd (%rsp), %xmm1
    mulsd %xmm0, %xmm1          // alpha*sum
    movsd (%r13,%rax,8), %xmm2  // w[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r13,%rax,8)

    // next row
    leaq (%r10,%r12,8), %r10
    incq %rax
    jmp .L3_outer
.L3_done:

    // ------------------------------------------------------------------
    // Epilogue
    // ------------------------------------------------------------------
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
