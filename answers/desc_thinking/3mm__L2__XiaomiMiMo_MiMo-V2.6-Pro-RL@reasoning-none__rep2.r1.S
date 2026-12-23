    .text
    .globl mm3
    .type mm3, @function
mm3:
    // System V AMD64 ABI: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Arguments:
    //   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    //   r9 = E
    //   8(%%rsp) = A, 16 = B, 24 = F, 32 = C, 40 = D, 48 = G

    // Allocate local stack space and move pointer arguments
    subq $48, %rsp

    movq %rdi, 0(%rsp)        // ni
    movq %rsi, 8(%rsp)        // nj
    movq %rdx, 16(%rsp)       // nk
    movq %rcx, 24(%rsp)       // nl
    movq %r8,  32(%rsp)       // nm

    // Stack layout after subq $48:
    //   0(%rsp) = ni
    //   8(%rsp) = nj
    //   16(%rsp) = nk
    //   24(%rsp) = nl
    //   32(%rsp) = nm
    //   40(%rsp) = scratch
    //   48(%rsp) = saved rbx
    //   56(%rsp) = saved r12
    //   64(%rsp) = saved r13
    //   72(%rsp) = saved r14
    //   80(%rsp) = saved r15
    //   88(%rsp) = return address
    //   96(%rsp) = A
    //   104(%rsp) = B
    //   112(%rsp) = F
    //   120(%rsp) = C
    //   128(%rsp) = D
    //   136(%rsp) = G

    // E is in r9

    // --- Matrix Multiply E = A * B ---
    // E is ni x nj. A is ni x nk. B is nk x nj.
    // E(i,j) = sum_k A(i,k) * B(k,j)

    movq 96(%rsp), %r13       // r13 = A
    movq 104(%rsp), %r14      // r14 = B
    // r9 = E

    movq 0(%rsp), %rdi        // rdi = ni
    movq 8(%rsp), %rsi        // rsi = nj
    movq 16(%rsp), %rdx       // rdx = nk

    xorq %r10, %r10           // i = 0
_AB_i_loop:
    cmpq %rdi, %r10
    jge _AB_i_done

    xorq %r11, %r11           // j = 0
_AB_j_loop:
    cmpq %rsi, %r11
    jge _AB_j_done

    // E(i,j) at r9 + (i*nj + j)*8
    movq %r10, %rax
    imulq %rsi, %rax          // rax = i * nj
    addq %r11, %rax           // rax = i * nj + j
    leaq (%r9, %rax, 8), %rbx // rbx = &E[i][j]

    vxorpd %xmm2, %xmm2, %xmm2  // acc = 0.0

    xorq %r12, %r12           // k = 0
_AB_k_loop:
    cmpq %rdx, %r12
    jge _AB_k_done

    // A(i,k): r13 + (i*nk + k)*8
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r12, %rax
    vmovsd (%r13, %rax, 8), %xmm0 // xmm0 = A(i,k)

    // B(k,j): r14 + (k*nj + j)*8
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovsd (%r14, %rax, 8), %xmm1 // xmm1 = B(k,j)

    vmulsd %xmm1, %xmm0, %xmm0 // xmm0 = A(i,k)*B(k,j)
    vaddsd %xmm0, %xmm2, %xmm2 // acc += ...
    incq %r12
    jmp _AB_k_loop

_AB_k_done:
    vmovsd %xmm2, (%rbx)       // store E(i,j)
    incq %r11
    jmp _AB_j_loop

_AB_j_done:
    incq %r10
    jmp _AB_i_loop

_AB_i_done:

    // --- Matrix Multiply F = C * D ---
    // F is nj x nl. C is nj x nm. D is nm x nl.
    // F(j,l) = sum_m C(j,m) * D(m,l)

    movq 8(%rsp), %rsi         // rsi = nj
    movq 24(%rsp), %rcx        // rcx = nl
    movq 32(%rsp), %r8         // r8 = nm
    movq 120(%rsp), %r13       // r13 = C
    movq 128(%rsp), %r14       // r14 = D
    movq 112(%rsp), %r15       // r15 = F

    xorq %r10, %r10            // j = 0
_CD_j_loop:
    cmpq %rsi, %r10
    jge _CD_j_done

    xorq %r11, %r11            // l = 0
_CD_l_loop:
    cmpq %rcx, %r11
    jge _CD_l_done

    // F(j,l) at r15 + (j*nl + l)*8
    movq %r10, %rax
    imulq %rcx, %rax           // rax = j * nl
    addq %r11, %rax
    leaq (%r15, %rax, 8), %rbx // rbx = &F[j][l]

    vxorpd %xmm2, %xmm2, %xmm2

    xorq %r12, %r12            // m = 0
_CD_m_loop:
    cmpq %r8, %r12
    jge _CD_m_done

    // C(j,m): r13 + (j*nm + m)*8
    movq %r10, %rax
    imulq %r8, %rax
    addq %r12, %rax
    vmovsd (%r13, %rax, 8), %xmm0

    // D(m,l): r14 + (m*nl + l)*8
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    vmovsd (%r14, %rax, 8), %xmm1

    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    incq %r12
    jmp _CD_m_loop

_CD_m_done:
    vmovsd %xmm2, (%rbx)
    incq %r11
    jmp _CD_l_loop

_CD_l_done:
    incq %r10
    jmp _CD_j_loop

_CD_j_done:

    // --- Matrix Multiply G = E * F ---
    // G is ni x nl. E is ni x nj. F is nj x nl.
    // G(i,l) = sum_j E(i,j) * F(j,l)

    movq 0(%rsp), %rdi         // rdi = ni
    movq 8(%rsp), %rsi         // rsi = nj
    movq 24(%rsp), %rcx        // rcx = nl
    // r9 = E (never clobbered)
    movq 112(%rsp), %r14       // r14 = F
    movq 136(%rsp), %r15       // r15 = G

    xorq %r10, %r10            // i = 0
_G_i_loop:
    cmpq %rdi, %r10
    jge _G_i_done

    xorq %r11, %r11            // l = 0
_G_l_loop:
    cmpq %rcx, %r11
    jge _G_l_done

    // G(i,l) at r15 + (i*nl + l)*8
    movq %r10, %rax
    imulq %rcx, %rax           // rax = i * nl
    addq %r11, %rax
    leaq (%r15, %rax, 8), %rbx // rbx = &G[i][l]

    vxorpd %xmm2, %xmm2, %xmm2

    xorq %r12, %r12            // j = 0
_G_j_loop:
    cmpq %rsi, %r12
    jge _G_j_done

    // E(i,j): r9 + (i*nj + j)*8
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    vmovsd (%r9, %rax, 8), %xmm0

    // F(j,l): r14 + (j*nl + l)*8
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    vmovsd (%r14, %rax, 8), %xmm1

    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    incq %r12
    jmp _G_j_loop

_G_j_done:
    vmovsd %xmm2, (%rbx)
    incq %r11
    jmp _G_l_loop

_G_l_done:
    incq %r10
    jmp _G_i_loop

_G_i_done:

    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
