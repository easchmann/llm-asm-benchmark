.text
.globl syrk
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    movq %rdi, %rbx     // n
    movq %rsi, %r12     // m
    movq %rdx, %r13     // C
    movq %rcx, %r14     // A

    // Persist alpha/beta in xmm15/xmm14 across the whole function
    vmovsd %xmm0, %xmm15
    vmovsd %xmm1, %xmm14

    xorq %r15, %r15    // i = 0

.L_row_loop:
    cmpq %rbx, %r15
    jge .L_done

    // row pointer for A[i]
    movq %r15, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r8     // A[i]

    xorq %r9, %r9      // j = 0

.L_col_loop:
    cmpq %r15, %r9
    jg .L_next_row

    // row pointer for A[j]
    movq %r9, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r10    // A[j]

    // dot accumulator ymm4
    vxorpd %ymm4, %ymm4, %ymm4

    xorq %r11, %r11    // k = 0

.L_vec_dot:
    movq %r12, %rax
    subq %r11, %rax
    cmpq $8, %rax
    jl .L_half_dot

    vmovupd (%r8,%r11,8), %ymm2
    vmovupd (%r10,%r11,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4

    addq $8, %r11
    jmp .L_vec_dot

.L_half_dot:
    movq %r12, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .L_scal_dot

    vmovupd (%r8,%r11,8), %xmm2
    vmovupd (%r10,%r11,8), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm4, %xmm4

    addq $4, %r11
    // fall through to scalar

.L_scal_dot:
    cmpq %r12, %r11
    jge .L_dot_done

    vmovsd (%r8,%r11,8), %xmm2
    vmovsd (%r10,%r11,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4

    incq %r11
    jmp .L_scal_dot

.L_dot_done:
    // horizontal sum ymm4 -> xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    // Load C[i,j] - row-major index i*n + j
    movq %r15, %rax
    imulq %rbx, %rax
    addq %r9, %rax
    leaq (%r13,%rax,8), %rsi
    // NOTE: rsi is caller-saved & unused from here, reuse safely

    vmovsd (%rsi), %xmm3   // C[i,j]

    // C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd %xmm15, %xmm4, %xmm2    // alpha*dot
    vmulsd %xmm14, %xmm3, %xmm3    // beta*C
    vaddsd %xmm3, %xmm2, %xmm3
    vmovsd %xmm3, (%rsi)

    incq %r9
    jmp .L_col_loop

.L_next_row:
    incq %r15
    jmp .L_row_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
