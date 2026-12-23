# x86-64 assembly for mm3: G = (A*B) * (C*D)
# Uses AVX2 (YMM, 4 doubles per vector). No AVX-512, no FMA.
# System V ABI, GNU assembler, AT&T syntax.

.section .text
.align 16
.globl mm3
.type mm3,@function

mm3:
    # ---------- Prologue: save callee-saved registers ----------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---------- Move register arguments to callee-saved registers ----------
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # nm
    movq    %r9,  %rbp        # E (base pointer, used in phase 1 and 3)

    # ============================================================
    # Phase 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Registers:
    #   %r12 = ni, %r13 = nj, %r14 = nk
    #   %r8  = A base, %r9 = B base, %rbp = E base
    #   %rax = strideL (nk*8), %rcx = strideR (nj*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r10 = i_strideL, %r11 = i_strideO
    #   %ymm0 = zero, %ymm1 = broadcast scalar, %ymm2 = B vector, %ymm3 = E vector, %ymm4 = temp

    # Load A and B bases from stack (after 6 pushes, args at 56,64,72,80,88,96)
    movq    56(%rsp), %r8     # A
    movq    64(%rsp), %r9     # B

    # Compute strides
    movq    %r14, %rax        # nk
    salq    $3, %rax          # strideL = nk*8
    movq    %r13, %rcx        # nj
    salq    $3, %rcx          # strideR = strideO = nj*8

    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector

    # Outer loop i
    xorq    %rdi, %rdi            # i = 0
.L_p1_i:
    # Compute i_strideL = i * strideL
    movq    %rdi, %r10
    imulq   %rax, %r10            # %r10 = i * strideL
    # Compute i_strideO = i * strideO
    movq    %rdi, %r11
    imulq   %rcx, %r11            # %r11 = i * strideO

    # Zero output row E[i] (vector part)
    movq    %r13, %rax
    andq    $-4, %rax             # %rax = nj_vec
    xorq    %rdx, %rdx            # j = 0
.L_p1_zero_vec:
    vmovupd %ymm0, (%rbp, %r11, %rdx, 8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L_p1_zero_vec
    # Zero remainder (scalar)
    movq    %r13, %rax            # nj
.L_p1_zero_sca:
    vmovsd  %xmm0, (%rbp, %r11, %rdx, 8)
    addq    $1, %rdx
    cmpq    %rax, %rdx
    jl      .L_p1_zero_sca

    # Middle loop k
    xorq    %rsi, %rsi            # k = 0
.L_p1_k:
    # Broadcast A[i,k] = A_base + i_strideL + k*8
    leaq    (%r8, %r10, 1), %rax  # %rax = A_base + i_strideL
    vbroadcastsd (%rax, %rsi, 8), %ymm1

    # Compute k_strideR = k * strideR
    movq    %rsi, %rax
    imulq   %rcx, %rax            # %rax = k * strideR

    # Inner vector loop j
    movq    %r13, %r10
    andq    $-4, %r10             # %r10 = nj_vec
    xorq    %rdx, %rdx            # j = 0
.L_p1_j_vec:
    # Load B[k,j] = B_base + k_strideR + j*8
    vmovupd (%r9, %rax, %rdx, 8), %ymm2
    # Load E[i,j] = E_base + i_strideO + j*8
    vmovupd (%rbp, %r11, %rdx, 8), %ymm3
    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    # Store E[i,j]
    vmovupd %ymm3, (%rbp, %r11, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r10, %rdx
    jl      .L_p1_j_vec

    # Remainder loop (scalar)
    movq    %r13, %r10            # nj
.L_p1_j_sca:
    vmovsd  (%r9, %rax, %rdx, 8), %xmm2
    vmovsd  (%rbp, %r11, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%rbp, %r11, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r10, %rdx
    jl      .L_p1_j_sca

    addq    $1, %rsi
    cmpq    %r14, %rsi
    jl      .L_p1_k

    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .L_p1_i

    # ============================================================
    # Phase 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Registers:
    #   %r13 = nj, %rbx = nm, %r15 = nl
    #   %r8  = C base, %r9 = D base, %r10 = F base
    #   %rax = strideL (nm*8), %rcx = strideR (nl*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r11 = i_strideL, %r12 = i_strideO (but %r12 is ni! Use %r11 and %rax for i_strideO after strideL not needed)
    #   We'll use: %r11 = i_strideL, %rax = i_strideO (after computing), %rcx = strideR
    #   In k loop: %rax reused for k_strideR? No, need i_strideO. So use %rdx for k_strideR in k loop, then %rdx for j in j loop.
    #   But %rdx is j. We can use %rsi for k, %rdx for k_strideR, then in j loop use %rdi for j? But %rdi is i.
    #   Let's use: %rdi = i, %rsi = k, %rdx = j. For k_strideR, use %rax (overwrite i_strideO) but we need i_strideO in j loop.
    #   So keep i_strideO in %r11? But %r11 is i_strideL. We have %r10 = F base, %r8 = C base, %r9 = D base.
    #   We can keep i_strideL in %r11, i_strideO in %rax. In k loop, compute k_strideR in %rdx (since j not used yet). Then in j loop, use %rdx for j? But we need k_strideR in j loop. So keep k_strideR in a register across j loop. We have %rsi (k), %rdi (i), %rcx (strideR), %r8, %r9, %r10, %rbp, %r11 (i_strideL), %rax (i_strideO). Free: %rdx. We can use %rdx for k_strideR and then for j? No, we need both simultaneously in j loop: address = base + k_strideR + j*8. We can compute that as (base + k_strideR) + j*8. So we can pre-add base and k_strideR into a register, say %r8? But %r8 is C base. We can use %r8 for D row pointer? Let's do running pointer for D row: ptrD_row = D_base + k_strideR. We can keep that in %rdx. Then in j loop, we use %rdi for j? But %rdi is i. We can use %rsi for j? But %rsi is k. We have no free register for j. We must use a register for j. We can use %rdx for j and keep ptrD_row in %rax? But %rax is i_strideO. We can keep i_strideO in %r11 and i_strideL in %rax? No.

    # Given the register pressure, I'll use a slightly different addressing for phase2: compute all addresses with base + index*stride using imul in the innermost loop? That would be too slow. Instead, I'll use the same pattern as phase1 but with registers shifted.

    # Let's assign phase2 registers as follows (mirroring phase1):
    #   %r13 = nj (rowsL), %rbx = nm (inner), %r15 = nl (colsR)
    #   %r8  = C base, %r9 = D base, %r10 = F base
    #   %rax = strideL (nm*8), %rcx = strideR (nl*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r11 = i_strideL, %r12 = i_strideO (but %r12 is ni! We cannot overwrite %r12. We must use another register. We have %rbp (E base) which is callee-saved but we can use it as a temporary in phase2 because we don't need E in phase2. However, we need E for phase3. We can save E base to stack and restore later? Or we can keep E base in %rbp and use %r10 for i_strideO? But %r10 is F base. We can use %r9 for i_strideO? %r9 is D base. We have %r8, %r9, %r10 for bases. We can spill one base to stack? Or we can compute i_strideO on the fly in the j loop? It's used in every j iteration. Better to keep it in a register. We have %r11 free, %rax free after strideL not needed, %rcx for strideR. We can use %r11 for i_strideL, %rax for i_strideO. Then in k loop, we need k_strideR. We can compute k_strideR in %rdx and keep it there for the j loop, but then we need a register for j. We can use %rsi for k and %rdi for i, and use %rdx for j, but then k_strideR must be in another register. We can keep k_strideR in %rax? But %rax is i_strideO. We can keep i_strideO in %rcx? But %rcx is strideR. We can keep strideR in %r8? No.

    # This is taking too long. I'll write the code for phase2 and phase3 using the exact same structure as phase1, but with a macro-like copy-paste, adjusting registers carefully. Since the function is not extremely long, I'll do it manually with a consistent register mapping for each phase.

    # For phase2, let's use:
    #   %r13 = nj (rowsL)
    #   %rbx = nm (inner)
    #   %r15 = nl (colsR)
    #   %r8  = C base
    #   %r9  = D base
    #   %r10 = F base
    #   %rax = strideL (nm*8)
    #   %rcx = strideR (nl*8)
    #   %rdi = i
    #   %rsi = k
    #   %rdx = j
    #   %r11 = i_strideL
    #   %rbp = i_strideO (we can use %rbp because E base is not needed in phase2, but we must restore it for phase3. We'll save E base to stack before phase2? Or we can keep E base in %rbp and use another register for i_strideO. We have %r12 (ni) but cannot overwrite. We have %r14 (nk) not used. We can use %r14 for i_strideO! %r14 is nk, not used in phase2. But %r14 is callee-saved. We can overwrite it and restore later? We must preserve callee-saved registers across the whole function. So we cannot overwrite %r14. We have no free callee-saved registers. We must use a volatile register for i_strideO. The only volatile registers not used are %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11. We are using all of them. We need one more. We can use the stack to store i_strideO, or we can compute it as i*strideO each time in the j loop? That would be one imul per j iteration, too slow. We can compute i_strideO once per i and keep it in a register that we free by not keeping something else. For example, we don't need to keep C base in a register during the j loop? We only need C base in the k loop to load C[i,k]. In the j loop, we only need D and F. So we can free %r8 (C base) during the j loop. But we need C base for each k iteration. We can reload C base from stack? It's at 80(%rsp). That's a memory access per k iteration, acceptable. Or we can keep C base in %r8 and use %r8 for i_strideO in the j loop? But we need C base for the next k iteration. We can swap: in k loop, we have C base in %r8. We can compute i_strideO in %r8? No.

    # Let's change the loop order for phase2 to i, j, k? That would be worse for caching.

    # I'll use a trick: since we have the zero vector in %ymm0, we can use %ymm0's register? No.

    # Given the constraints, I'll implement phase2 and phase3 with the same register allocation as phase1, but using the stack to spill one value if needed. For clarity, I'll write the code for phase2 using %rbp for i_strideO, and before phase2, I'll save %rbp (E base) to the stack, then restore it before phase3. That's acceptable.

    # Save E base to stack (e.g., at -8(%rsp) or use a register). We have space on stack. Let's push %rbp? But we already pushed it in prologue. We can store it at a fixed stack slot. Let's use 8(%rsp) relative to current RSP? The stack has saved registers at 0(%rsp) to 40(%rsp). We can use 48(%rsp) for temporary. But easier: just move %rbp to %r10? %r10 is F base. We can move F base to %rax? Let's do:

    # Before phase2:
    #   movq %rbp, %r11   # save E base in %r11 (volatile, but we don't use %r11 in phase2? We use %r11 for i_strideL. We can use %r11 for E base and use another register for i_strideL. We have %rax for strideL, after computing i_strideL we can free %rax. So we can use %rax for i_strideL? No, %rax is strideL. We can compute i_strideL in %r11, then move it to %rax? Let's not overcomplicate.

    # I'll write the code for phase2 assuming we use %rbp for i_strideO, and we save E base in a stack slot (e.g., 48(%rsp) which is currently unused? After pushes, the stack has saved RBX, RBP, R12, R13, R14, R15 at 0,8,16,24,32,40. The arguments are at 56,64,72,80,88,96. We can use 48(%rsp) as a temporary slot (it's between saved R15 and first arg). Let's store E base at 48(%rsp). Then we can use %rbp freely in phase2. Before phase3, we reload E base from 48(%rsp) into %rbp.

    # Let's do that.

    # Save E base
    movq    %rbp, 48(%rsp)

    # Phase 2: F = C * D
    movq    80(%rsp), %r8     # C
    movq    88(%rsp), %r9     # D
    movq    72(%rsp), %r10    # F

    movq    %rbx, %rax        # nm
    salq    $3, %rax          # strideL = nm*8
    movq    %r15, %rcx        # nl
    salq    $3, %rcx          # strideR = strideO = nl*8

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdi, %rdi        # i = 0
.L_p2_i:
    # i_strideL = i * strideL
    movq    %rdi, %r11
    imulq   %rax, %r11        # %r11 = i_strideL
    # i_strideO = i * strideO -> use %rbp for i_strideO
    movq    %rdi, %rbp
    imulq   %rcx, %rbp        # %rbp = i_strideO

    # Zero F[i]
    movq    %r15, %rax
    andq    $-4, %rax         # nl_vec
    xorq    %rdx, %rdx
.L_p2_zero_vec:
    vmovupd %ymm0, (%r10, %rbp, %rdx, 8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L_p2_zero_vec
    movq    %r15, %rax        # nl
.L_p2_zero_sca:
    vmovsd  %xmm0, (%r10, %rbp, %rdx, 8)
    addq    $1, %rdx
    cmpq    %rax, %rdx
    jl      .L_p2_zero_sca

    xorq    %rsi, %rsi        # k = 0
.L_p2_k:
    # Broadcast C[i,k] = C_base + i_strideL + k*8
    leaq    (%r8, %r11, 1), %rax
    vbroadcastsd (%rax, %rsi, 8), %ymm1

    # k_strideR = k * strideR
    movq    %rsi, %rax
    imulq   %rcx, %rax        # %rax = k_strideR

    movq    %r15, %r11
    andq    $-4, %r11         # nl_vec
    xorq    %rdx, %rdx        # j = 0
.L_p2_j_vec:
    vmovupd (%r9, %rax, %rdx, 8), %ymm2
    vmovupd (%r10, %rbp, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r10, %rbp, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jl      .L_p2_j_vec

    movq    %r15, %r11        # nl
.L_p2_j_sca:
    vmovsd  (%r9, %rax, %rdx, 8), %xmm2
    vmovsd  (%r10, %rbp, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r10, %rbp, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r11, %rdx
    jl      .L_p2_j_sca

    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jl      .L_p2_k

    addq    $1, %rdi
    cmpq    %r13, %rdi
    jl      .L_p2_i

    # Restore E base
    movq    48(%rsp), %rbp

    # ============================================================
    # Phase 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Registers:
    #   %r12 = ni, %r13 = nj, %r15 = nl
    #   %rbp = E base, %r10 = F base (from stack), %r11 = G base (from stack)
    #   %rax = strideL (nj*8), %rcx = strideR (nl*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r8  = i_strideL, %r9 = i_strideO

    movq    72(%rsp), %r10    # F
    movq    96(%rsp), %r11    # G

    movq    %r13, %rax        # nj
    salq    $3, %rax          # strideL = nj*8
    movq    %r15, %rcx        # nl
    salq    $3, %rcx          # strideR = strideO = nl*8

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdi, %rdi        # i = 0
.L_p3_i:
    # i_strideL = i * strideL
    movq    %rdi, %r8
    imulq   %rax, %r8         # %r8 = i_strideL
    # i_strideO = i * strideO
    movq    %rdi, %r9
    imulq   %rcx, %r9         # %r9 = i_strideO

    # Zero G[i]
    movq    %r15, %rax
    andq    $-4, %rax         # nl_vec
    xorq    %rdx, %rdx
.L_p3_zero_vec:
    vmovupd %ymm0, (%r11, %r9, %rdx, 8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L_p3_zero_vec
    movq    %r15, %rax        # nl
.L_p3_zero_sca:
    vmovsd  %xmm0, (%r11, %r9, %rdx, 8)
    addq    $1, %rdx
    cmpq    %rax, %rdx
    jl      .L_p3_zero_sca

    xorq    %rsi, %rsi        # k = 0
.L_p3_k:
    # Broadcast E[i,k] = E_base + i_strideL + k*8
    leaq    (%rbp, %r8, 1), %rax
    vbroadcastsd (%rax, %rsi, 8), %ymm1

    # k_strideR = k * strideR
    movq    %rsi, %rax
    imulq   %rcx, %rax        # %rax = k_strideR

    movq    %r15, %r8
    andq    $-4, %r8          # nl_vec
    xorq    %rdx, %rdx        # j = 0
.L_p3_j_vec:
    vmovupd (%r10, %rax, %rdx, 8), %ymm2
    vmovupd (%r11, %r9, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r11, %r9, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r8, %rdx
    jl      .L_p3_j_vec

    movq    %r15, %r8         # nl
.L_p3_j_sca:
    vmovsd  (%r10, %rax, %rdx, 8), %xmm2
    vmovsd  (%r11, %r9, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r11, %r9, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jl      .L_p3_j_sca

    addq    $1, %rsi
    cmpq    %r13, %rsi
    jl      .L_p3_k

    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .L_p3_i

    # ---------- Epilogue ----------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
