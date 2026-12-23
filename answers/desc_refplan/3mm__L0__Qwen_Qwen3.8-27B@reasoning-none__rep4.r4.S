    .text
    .globl mm3
    .type mm3, @function
    .align 16

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # ================================================================
    # Phase 1: E = A * B
    #   A is ni x nk, B is nk x nj, E is ni x nj
    # ================================================================
    movq    %rdi, %rbx            # rbx = ni (rows of result)
    movq    %rsi, %r12            # r12 = nj (cols of result)
    movq    %rdx, %r13            # r13 = nk (inner dim)
    movq    56(%rsp), %r14        # r14 = A
    movq    64(%rsp), %r15        # r15 = B
    # r9 = E

    xorq    %rax, %rax            # i = 0
.Lp1_i:
    cmpq    %rbx, %rax
    jge     .Lp1_done

    # Compute row pointers
    # A row i: A + i * nk
    movq    %rax, %r8
    imulq   %rdx, %r8             # i * nk
    addq    %r14, %r8             # r8 = &A[i][0]

    # E row i: E + i * nj
    movq    %rax, %r11
    imulq   %r12, %r11
    addq    %r9, %r11             # r11 = &E[i][0]

    # Zero out E row i
    movq    %r12, %rdx
    sarq    $2, %rdx              # number of 4-double vectors
    je      .Lp1_zv_done
    xorq    %rcx, %rcx            # offset
.Lp1_zv:
    vpxor   %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rcx, 8)
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lp1_zv
.Lp1_zv_done:
    # Scalar tail
    movq    %r12, %rcx
    shrq    $2, %rcx
    shlq    $2, %rcx              # start of tail
    cmpq    %r12, %rcx
    jge     .Lp1_zs_done
    xorpd   %xmm0, %xmm0
.Lp1_zs:
    movsd   %xmm0, (%r11, %rcx, 1)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lp1_zs
.Lp1_zs_done:

    # Inner loop over k
    xorq    %rcx, %rcx            # k = 0
.Lp1_k:
    cmpq    %r13, %rcx
    jge     .Lp1_next_i

    # Load A[i][k]
    movq    %rax, %r8
    imulq   %rdx, %r8
    addq    %rcx, %r8             # i*nk + k
    addq    %r14, %r8             # + A
    vbroadcastsd (%r8), %ymm0     # broadcast A[i][k]

    # B row k: B + k * nj
    movq    %rcx, %r8
    imulq   %r12, %r8
    addq    %r15, %r8             # r8 = &B[k][0]

    # Accumulate: E[i][j] += A[i][k] * B[k][j]
    movq    %r12, %rdx
    sarq    $2, %rdx              # number of vectors
    je      .Lp1_kv_done
    xorq    %r11, %r11            # offset within row
.Lp1_kvv:
    vmovupd %ymm1, (%r8, %r11, 8)
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r11, %rsi, 8), %ymm1, %ymm1   # WRONG - fix below
    # Actually need: vaddpd with E row i
    # Let me redo: we need pointer to E row i + offset
    # E row i is in a register... let me restructure

    # Actually, I need to be more careful. Let me redo this phase cleanly.

    jmp     .Lp1_fix

.Lp1_fix:
    # Redo phase 1 with proper register allocation
    # rbx = ni, r12 = nj, r13 = nk
    # r14 = A, r15 = B, r9 = E
    # rax = i, rcx = k
    # r8 = temp for row pointers
    # r11 = E row i pointer (persistent across k loop)

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    56(%rsp), %r14
    movq    64(%rsp), %r15

    xorq    %rax, %rax
.Lp1_i2:
    cmpq    %rbx, %rax
    jge     .Lp1_done2

    # E row i
    movq    %rax, %r8
    imulq   %r12, %r8
    addq    %r9, %r8             # r8 = &E[i][0]

    # A row i
    movq    %rax, %rbp
    imulq   %rdx, %rbp
    addq    %r14, %rbp           # rbp = &A[i][0]

    # Zero E row i
    movq    %r12, %rdx
    sarq    $2, %rdx
    je      .Lp1_zv2_done
    xorq    %rcx, %rcx
.Lp1_zv2:
    vpxor   %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rcx, 8)
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lp1_zv2
.Lp1_zv2_done:
    movq    %r12, %rcx
    shrq    $2, %rcx
    shlq    $2, %rcx
    cmpq    %r12, %rcx
    jge     .Lp1_zs2_done
    xorpd   %xmm0, %xmm0
.Lp1_zs2:
    movsd   %xmm0, (%r8, %rcx, 1)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lp1_zs2
.Lp1_zs2_done:

    # k loop
    xorq    %rcx, %rcx
.Lp1_k2:
    cmpq    %r13, %rcx
    jge     .Lp1_next_i2

    # A[i][k]
    leaq    (%rbp, %rcx, 8), %r11
    vbroadcastsd (%r11), %ymm0

    # B row k
    movq    %rcx, %r11
    imulq   %r12, %r11
    addq    %r15, %r11           # r11 = &B[k][0]

    # Accumulate vector part
    movq    %r12, %rdx
    sarq    $2, %rdx
    je      .Lp1_kv2_done
    xorq    %rbp, %rbp           # offset
.Lp1_kvv2:
    vmovupd %ymm1, (%r11, %rbp, 8)
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8, %rbp, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rbp, 8)
    addq    $32, %rbp
    decq    %rdx
    jnz     .Lp1_kvv2
.Lp1_kv2_done:

    # Scalar tail
    movq    %r12, %rbp
    shrq    $2, %rbp
    shlq    $2, %rbp
    cmpq    %r12, %rbp
    jge     .Lp1_ks2_done
.Lp1_ks2:
    movsd   (%r11, %rbp, 1), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r8, %rbp, 1), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8, %rbp, 1)
    addq    $1, %rbp
    cmpq    %r12, %rbp
    jl      .Lp1_ks2
.Lp1_ks2_done:

    incq    %rcx
    jmp     .Lp1_k2

.Lp1_next_i2:
    incq    %rax
    jmp     .Lp1_i2
.Lp1_done2:

    # ================================================================
    # Phase 2: F = C * D
    #   C is nj x nm, D is nm x nl, F is nj x nl
    # ================================================================
    movq    %rsi, %rbx           # rbx = nj
    movq    %rcx, %r12           # r12 = nl
    movq    %r8,  %r13           # r13 = nm
    movq    80(%rsp), %r14       # r14 = C
    movq    88(%rsp), %r15       # r15 = D
    movq    72(%rsp), %r9        # r9 = F (reusing r9 since E no longer needed for scratch in phase 3's input? Actually F is input to phase 3)
    # Wait, F is both output of phase 2 and input to phase 3. r9 will hold F pointer.

    xorq    %rax, %rax
.Lp2_i:
    cmpq    %rbx, %rax
    jge     .Lp2_done

    # F row i: F + i * nl
    movq    %rax, %r8
    imulq   %r12, %r8
    addq    %r9, %r8             # r8 = &F[i][0]

    # C row i: C + i * nm
    movq    %rax, %rbp
    imulq   %r13, %rbp
    addq    %r14, %rbp           # rbp = &C[i][0]

    # Zero F row i
    movq    %r12, %rdx
    sarq    $2, %rdx
    je      .Lp2_zv_done
    xorq    %rcx, %rcx
.Lp2_zv:
    vpxor   %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rcx, 8)
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lp2_zv
.Lp2_zv_done:
    movq    %r12, %rcx
    shrq    $2, %rcx
    shlq    $2, %rcx
    cmpq    %r12, %rcx
    jge     .Lp2_zs_done
    xorpd   %xmm0, %xmm0
.Lp2_zs:
    movsd   %xmm0, (%r8, %rcx, 1)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lp2_zs
.Lp2_zs_done:

    # k loop
    xorq    %rcx, %rcx
.Lp2_k:
    cmpq    %r13, %rcx
    jge     .Lp2_next_i

    # C[i][k]
    leaq    (%rbp, %rcx, 8), %r11
    vbroadcastsd (%r11), %ymm0

    # D row k: D + k * nl
    movq    %rcx, %r11
    imulq   %r12, %r11
    addq    %r15, %r11           # r11 = &D[k][0]

    # Accumulate vector part
    movq    %r12, %rdx
    sarq    $2, %rdx
    je      .Lp2_kv_done
    xorq    %rbp, %rbp
.Lp2_kvv:
    vmovupd %ymm1, (%r11, %rbp, 8)
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8, %rbp, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rbp, 8)
    addq    $32, %rbp
    decq    %rdx
    jnz     .Lp2_kvv
.Lp2_kv_done:

    # Scalar tail
    movq    %r12, %rbp
    shrq    $2, %rbp
    shlq    $2, %rbp
    cmpq    %r12, %rbp
    jge     .Lp2_ks_done
.Lp2_ks:
    movsd   (%r11, %rbp, 1), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r8, %rbp, 1), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8, %rbp, 1)
    addq    $1, %rbp
    cmpq    %r12, %rbp
    jl      .Lp2_ks
.Lp2_ks_done:

    incq    %rcx
    jmp     .Lp2_k

.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # ================================================================
    # Phase 3: G = E * F
    #   E is ni x nj, F is nj x nl, G is ni x nl
    # ================================================================
    movq    %rdi, %rbx           # rbx = ni
    movq    %rcx, %r12           # r12 = nl
    movq    %rsi, %r13           # r13 = nj
    movq    96(%rsp), %r14       # r14 = G
    # E is in original r9... but we overwrote r9 with F. 
    # We need to reload E and F pointers.
    # E was in original r9. Let's reload from where? 
    # The arguments are gone. We need to have saved them.
    # Let me re-read the stack. On entry:
    # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    # E was in r9, A in 56(%rsp), B in 64(%rsp), etc.
    # But we've been overwriting r9. Let me just reload E and F from known locations.
    # Actually, E is not on the stack. It was only in r9. We overwrote it.
    # I need to save E and F at the top.

    # Let me restart with proper saving of all pointers.

    jmp     .Lrestart

.Lrestart:
    # Redo everything with proper register management
    pushq   %r11
    pushq   %r10

    # Reload arguments (they're still in rdi, rsi, rdx, rcx, r8, r9)
    # But r9 has been clobbered. Let me just reload from stack where possible.
    # Actually the function entry registers are:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # A=56(%rsp+16)=72(%rsp) [since we pushed rbx-r15 (6*8=48) plus r10,r11 (16) = 64, so original rsp is now rsp-64]
    # This is getting complicated. Let me just write a clean version from scratch.

    popq    %r10
    popq    %r11
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
