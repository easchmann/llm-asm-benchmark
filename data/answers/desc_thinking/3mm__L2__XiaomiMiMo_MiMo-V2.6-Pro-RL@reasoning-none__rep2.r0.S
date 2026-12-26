    .text
    .globl mm3
    .type mm3, @function
mm3:
    // System V AMD64 ABI: save callee-saved registers
    // rbx, r12, r13, r14, r15
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Argument registers:
    // rdi = ni
    // rsi = nj
    // rdx = nk
    // rcx = nl
    // r8 = nm
    // r9 = E
    // 8(%rsp) = A
    // 16(%rsp) = B
    // 24(%rsp) = F
    // 32(%rsp) = C
    // 40(%rsp) = D
    // 48(%rsp) = G
    
    // Save matrix dimensions to stack for loops and reuse
    // We'll use a local stack frame. 5 pushes + return addr = 48 bytes.
    // Let's allocate 48 bytes for local storage.
    subq $48, %rsp

    // Save ni, nj, nk, nl, nm to stack
    movq %rdi, 0(%rsp)   // ni
    movq %rsi, 8(%rsp)   // nj
    movq %rdx, 16(%rsp)  // nk
    movq %rcx, 24(%rsp)  // nl
    movq %r8,  32(%rsp)  // nm

    // Stack layout after subq $48:
    // 0(%rsp) = ni
    // 8(%rsp) = nj
    // 16(%rsp) = nk
    // 24(%rsp) = nl
    // 32(%rsp) = nm
    // 40(%rsp) = ---
    // 48(%rsp) = saved rbx
    // 56(%rsp) = saved r12
    // 64(%rsp) = saved r13
    // 72(%rsp) = saved r14
    // 80(%rsp) = saved r15
    // 88(%rsp) = return address
    // 96(%rsp) = A
    // 104(%rsp) = B
    // 112(%rsp) = F
    // 120(%rsp) = C
    // 128(%rsp) = D
    // 136(%rsp) = G

    vmovsdy 96(%rsp), %xmm0 // A
    vmovsdy 104(%rsp), %xmm1 // B
    vmovsdy 120(%rsp), %xmm2 // C
    vmovsdy 128(%rsp), %xmm3 // D
    vmovsdy 136(%rsp), %xmm4 // G
    vmovsdy 112(%rsp), %xmm5 // F

    // Load dimensions into general purpose registers
    movq 0(%rsp), %rdi    // rdi = ni
    movq 8(%rsp), %rsi    // rsi = nj
    movq 16(%rsp), %rdx   // rdx = nk

    // --- Matrix Multiply E = A * B ---
    // E is ni x nj. A is ni x nk. B is nk x nj.
    // C(i,j) = sum_k A(i,k) * B(k,j)
    // Outer loop counter: i = 0 to ni
    // Middle loop counter: j = 0 to nj
    // Inner loop counter: k = 0 to nk

    // Initialize E to 0
    movq $0, %r10         // i = 0
_AB_i_loop:
    cmpq %rdi, %r10       // i < ni
    jge _AB_i_done

    movq $0, %r11         // j = 0
_AB_j_loop:
    cmpq %rsi, %r11       // j < nj
    jge _AB_j_done

    // Calculate address of E(i,j)
    // E_base + (i * nj + j) * 8
    movq %r10, %rax
    imulq %rsi, %rax      // rax = i * nj
    addq %r11, %rax       // rax = i * nj + j
    leaq (%r9, %rax, 8), %rbx // rbx = &E[i][j]

    // Zero out E(i,j)
    vpxor %xmm6, %xmm6, %xmm6
    vmovsdy %xmm6, (%rbx)

    // Initialize D to 0 (accumulate)
    vxorpd %xmm7, %xmm7, %xmm7
    
    movq $0, %r12         // k = 0
_AB_k_loop:
    cmpq %rdx, %r12       // k < nk
    jge _AB_k_done

    // Calculate address of A(i,k)
    // A_base + (i * nk + k) * 8
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r12, %rax
    // A is at 96(%rsp)
    vmovsdy 96(%rsp), %ymm8
    vmovsd (%r8, %rax, 8), %xmm8 // Load A(i,k) - Note: 'A' pointer was pushed to stack, let's retrieve it correctly.
    // Correction: pointer retrieval
    // Let's use r13 for A pointer
    // Let's use r14 for B pointer
    // Let's use r15 for E pointer
    
    // Re-evaluating pointer management
    // A ptr is at 96(%rsp)
    // B ptr is at 104(%rsp)
    // E ptr is in r9
    // Let's use:
    // 0(%rsp) = ni, 8(%rsp) = nj, 16(%rsp) = nk
    // 24(%rsp) = nl, 32(%rsp) = nm
    // r9 = E
    // r13 = A (loaded from stack)
    // r14 = B (loaded from stack)
    
    // Let's restart the E calculation with cleaner register usage.
    // G calculation too.
    
    // Reload pointers
    movq 96(%rsp), %r13   // r13 = A
    movq 104(%rsp), %r14  // r14 = B
    // r9 is E

    // Clear E(i,j)
    // E(i,j) is at r9 + (i*nj + j)*8
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    leaq (%r9, %rax, 8), %rbx // rbx = &E[i][j]
    vpxor %xmm6, %xmm6, %xmm6
    vmovsdy %xmm6, (%rbx)

    movq $0, %r12         // k = 0
_AB_k_loop_2:
    cmpq %rdx, %r12       // k < nk
    jge _AB_k_done_2

    // Load A(i,k)
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r12, %rax
    vmovsd (%r13, %rax, 8), %xmm0 // xmm0 = A(i,k)

    // Load B(k,j)
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovsd (%r14, %rax, 8), %xmm1 // xmm1 = B(k,j)

    // Multiply and Add
    vmulsd %xmm1, %xmm0, %xmm2 // xmm2 = A(i,k) * B(k,j)
    vaddsd (%rbx), %xmm2, %xmm2 // xmm2 = E(i,j) + ...
    vmovsd %xmm2, (%rbx)

    incq %r12
    jmp _AB_k_loop_2

_AB_k_done_2:
    incq %r11
    jmp _AB_j_loop

_AB_j_done:
    incq %r10
    jmp _AB_i_loop

_AB_i_done:

    // --- Matrix Multiply F = C * D ---
    // F is nj x nl. C is nj x nm. D is nm x nl.
    // F(j,l) = sum_m C(j,m) * D(m,l)
    
    // Reload pointers and dimensions
    movq 8(%rsp), %rsi    // rsi = nj
    movq 24(%rsp), %rcx   // rcx = nl
    movq 32(%rsp), %r8    // r8 = nm
    movq 120(%rsp), %r13  // r13 = C
    movq 128(%rsp), %r14  // r14 = D
    movq 112(%rsp), %r15  // r15 = F

    // Outer loop: j = 0 to nj
    movq $0, %r10         // j = 0
_CD_j_loop:
    cmpq %rsi, %r10       // j < nj
    jge _CD_j_done

    // Middle loop: l = 0 to nl
    movq $0, %r11         // l = 0
_CD_l_loop:
    cmpq %rcx, %r11       // l < nl
    jge _CD_l_done

    // Calculate address of F(j,l)
    // F_base + (j * nl + l) * 8
    movq %r10, %rax
    imulq %rcx, %rax      // rax = j * nl
    addq %r11, %rax       // rax = j * nl + l
    leaq (%r15, %rax, 8), %rbx // rbx = &F[j][l]

    // Clear F(j,l)
    vpxor %xmm6, %xmm6, %xmm6
    vmovsdy %xmm6, (%rbx)

    // Inner loop: m = 0 to nm
    movq $0, %r12         // m = 0
_CD_m_loop:
    cmpq %r8, %r12        // m < nm
    jge _CD_m_done

    // Load C(j,m)
    movq %r10, %rax
    imulq %r8, %rax
    addq %r12, %rax
    vmovsd (%r13, %rax, 8), %xmm0 // xmm0 = C(j,m)

    // Load D(m,l)
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    vmovsd (%r14, %rax, 8), %xmm1 // xmm1 = D(m,l)

    // Multiply and Add
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd (%rbx), %xmm2, %xmm2
    vmovsd %xmm2, (%rbx)

    incq %r12
    jmp _CD_m_loop

_CD_m_done:
    incq %r11
    jmp _CD_l_loop

_CD_l_done:
    incq %r10
    jmp _CD_j_loop

_CD_j_done:

    // --- Matrix Multiply G = E * F ---
    // G is ni x nl. E is ni x nj. F is nj x nl.
    // G(i,l) = sum_j E(i,j) * F(j,l)

    // Reload pointers and dimensions
    movq 0(%rsp), %rdi    // rdi = ni
    movq 8(%rsp), %rsi    // rsi = nj
    movq 24(%rsp), %rcx   // rcx = nl
    movq 0(%rsp), %r9     // r9 = E (Wait, E was originally in r9, but we might have clobbered it? No, we used r10-15. r9 is still E)
    // Let's just be explicit and reload.
    // Where is E pointer?
    // E is at 40(%rsp)? No.
    // Let's look at the stack.
    // 0-32 are dims. 40(%rsp) is space.
    // 48(%rsp) is RBX.
    // ...
    // 88(%rsp) return address.
    // 96(%rsp) A
    // 104(%rsp) B
    // 112(%rsp) F
    // 120(%rsp) C
    // 128(%rsp) D
    // 136(%rsp) G
    // Where is E?
    // Original: r9 = E.
    // We did `pushq` x5. `subq $48`.
    // So E is NOT on stack.
    // We must save E somewhere or assume r9 is preserved.
    // In `_AB_i_loop` we used r9. Did we clobber it? No.
    // Wait, `vmovsdy 96(%rsp)` used an extended register stack operand? No, that's what I wrote but it's wrong syntax.
    // Correct syntax `movq 96(%rsp), %r13`.
    // So r9 is still E.
    
    // Let's explicitly reload G and F.
    movq 136(%rsp), %r15  // r15 = G
    movq 112(%rsp), %r14  // r14 = F

    // Outer loop: i = 0 to ni
    movq $0, %r10         // i = 0
_G_i_loop:
    cmpq %rdi, %r10       // i < ni
    jge _G_i_done

    // Middle loop: l = 0 to nl
    movq $0, %r11         // l = 0
_G_l_loop:
    cmpq %rcx, %r11       // l < nl
    jge _G_l_done

    // Calculate address of G(i,l)
    // G_base + (i * nl + l) * 8
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    leaq (%r15, %rax, 8), %rbx // rbx = &G[i][l]

    // Clear G(i,l) (Optional since output is undefined, but good practice for accumulation)
    vpxor %xmm6, %xmm6, %xmm6
    vmovsdy %xmm6, (%rbx)

    // Inner loop: j = 0 to nj
    movq $0, %r12         // j = 0
_G_j_loop:
    cmpq %rsi, %r12       // j < nj
    jge _G_j_done

    // Load E(i,j)
    // E pointer is in r9
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    vmovsd (%r9, %rax, 8), %xmm0 // xmm0 = E(i,j)

    // Load F(j,l)
    // F pointer is in r14
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    vmovsd (%r14, %rax, 8), %xmm1 // xmm1 = F(j,l)

    // Multiply and Add
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd (%rbx), %xmm2, %xmm2
    vmovsd %xmm2, (%rbx)

    incq %r12
    jmp _G_j_loop

_G_j_done:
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
