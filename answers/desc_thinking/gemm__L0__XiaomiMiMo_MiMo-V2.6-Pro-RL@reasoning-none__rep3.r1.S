.globl gemm
.type gemm, @function

.text

// System V calling convention:
// rdi = ni, rsi = nj, rdx = nk
// xmm0 = alpha, xmm1 = beta
// rcx = C, r8 = A, r9 = B

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $0x8, %rsp   // align stack to 16

    // Args:
    // rdi=ni, rsi=nj, rdx=nk
    // xmm0=alpha, xmm1=beta
    // rcx=C, r8=A, r9=B

    movq %rdi, %r15      // r15 = ni
    movq %rsi, %r14      // r14 = nj
    movq %rdx, %r13      // r13 = nk
    movq %rcx, %r12      // r12 = C (base)
    movq %r8, %r11       // r11 = A (base)
    movq %r9, %r10       // r10 = B (base)

    vbroadcastsd %xmm1, %ymm8  // ymm8 = beta (4x)
    vbroadcastsd %xmm0, %ymm9  // ymm9 = alpha (4x)

    xorq %rbx, %rbx      // rbx = i = 0

.Li:
    cmpq %r15, %rbx
    jge .Ldone

    // C_ptr = &C[i * nj]
    movq %rbx, %rax
    imulq %r14, %rax
    leaq (%r12, %rax, 8), %rdi  // rdi = &C[i*nj]

    // Scale C row by beta
    xorq %rsi, %rsi  // rsi = j

    // Determine chunk size for vectorization
    movq %r14, %rcx
    andq $-4, %rcx    // number of elements divisible by 4

.Lbeta_vec:
    cmpq %rcx, %rsi
    jge .Lbeta_tail

    vmovupd (%rdi, %rsi, 8), %ymm0
    vmulpd %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rsi, 8)

    addq $4, %rsi
    jmp .Lbeta_vec

.Lbeta_tail:
    cmpq %r14, %rsi
    jge .Lk

    movsd (%rdi, %rsi, 8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdi, %rsi, 8)
    incq %rsi
    jmp .Lbeta_tail

.Lk:
    xorq %r9, %r9     // r9 = k = 0

.Lk_loop:
    cmpq %r13, %r9
    jge .Li_next

    // A_val = A[i * nk + k]
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r11, %rax, 8), %r8
    movsd (%r8, %r9, 8), %xmm0
    mulsd %xmm9, %xmm0  // xmm0 = alpha * A[i*nk+k]

    // broadcast to ymm7
    vbroadcastsd %xmm0, %ymm7

    // B_ptr = &B[k * nj]
    movq %r9, %rax
    imulq %r14, %rax
    leaq (%r10, %rax, 8), %r8   // r8 = &B[k*nj]

    // j loop (vectorized part)
    xorq %rsi, %rsi    // rsi = j

.Lj_vec:
    movq %r14, %rcx
    andq $-4, %rcx
    cmpq %rcx, %rsi
    jge .Lj_tail

    vmovupd (%r8, %rsi, 8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vaddpd (%rdi, %rsi, 8), %ymm0, %ymm1
    vmovupd %ymm1, (%rdi, %rsi, 8)

    addq $4, %rsi
    jmp .Lj_vec

.Lj_tail:
    cmpq %r14, %rsi
    jge .Lj_finish

    movsd (%r8, %rsi, 8), %xmm0
    mulsd %xmm7, %xmm0
    addsd (%rdi, %rsi, 8), %xmm0
    movsd %xmm0, (%rdi, %rsi, 8)
    incq %rsi
    jmp .Lj_tail

.Lj_finish:
    incq %r9
    jmp .Lk_loop

.Li_next:
    incq %rbx
    jmp .Li

.Ldone:
    addq $0x8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
