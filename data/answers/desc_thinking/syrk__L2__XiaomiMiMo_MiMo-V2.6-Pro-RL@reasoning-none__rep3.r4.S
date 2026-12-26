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
    movq %rdi, %r12    // n
    movq %rsi, %r13    // m
    movq %rdx, %r14    // C
    movq %rcx, %r15    // A

    // Save alpha/beta in r8/r9 as raw bits
    movq %xmm0, %r8
    movq %xmm1, %r9

    xorq %rbx, %rbx    // i = 0

.L_row_loop:
    cmpq %r12, %rbx
    jge .L_done

    // row pointer for A[i]
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r10     // A[i]

    xorq %r11, %r11    // j = 0

.L_col_loop:
    cmpq %rbx, %r11
    jg .L_next_row

    // row pointer for A[j]
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rsi    // A[j]

    // dot accumulator ymm4
    vxorpd %ymm4, %ymm4, %ymm4

    xorq %rcx, %rcx    // k = 0

.L_vec_dot:
    movq %r13, %rax
    subq %rcx, %rax
    cmpq $8, %rax
    jl .L_half_dot

    vmovupd (%r10,%rcx,8), %ymm2
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4

    addq $8, %rcx
    jmp .L_vec_dot

.L_half_dot:
    movq %r13, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .L_scal_dot

    vmovupd (%r10,%rcx,8), %xmm2
    vmovupd (%rsi,%rcx,8), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm4, %xmm4

    addq $4, %rcx
    jmp .L_scal_dot

.L_scal_dot:
    cmpq %r13, %rcx
    jge .L_dot_done

    vmovsd (%r10,%rcx,8), %xmm2
    vmovsd (%rsi,%rcx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4

    incq %rcx
    jmp .L_scal_dot

.L_dot_done:
    // horizontal sum ymm4 -> xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    // Load C[i,j] - row-major index i*n + j
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r11, %rax
    leaq (%r14,%rax,8), %rdx

    // Reload alpha/beta to xmm registers
    movq %r8, %xmm0
    movq %r9, %xmm1

    vmovsd (%rdx), %xmm3   // C[i,j]

    // C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd %xmm0, %xmm4, %xmm2    // alpha*dot
    vmulsd %xmm1, %xmm3, %xmm3    // beta*C
    vaddsd %xmm3, %xmm2, %xmm3
    vmovsd %xmm3, (%rdx)

    incq %r11
    jmp .L_col_loop

.L_next_row:
    incq %rbx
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
