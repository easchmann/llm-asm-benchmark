.section .text
.global mm3
.type mm3, @function

mm3:
    # Prologue: Save non-volatile registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument assignments (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # R8  = nm, R9  = E
    # Stack (after saving 6 regs, RSP is 16-byte aligned):
    # [RSP+48] = A, [RSP+56] = B, [RSP+64] = F, [RSP+72] = C, [RSP+80] = D, [RSP+88] = G

    movq %rdi, %r14       # r14 = ni
    movq %rsi, %r15       # r15 = nj
    movq %rdx, %r12       # r12 = nk
    movq %rcx, %r13       # r13 = nl
    movq %r8,  %r11       # r11 = nm
    movq %r9,  %r10       # r10 = E (base)

    movq 48(%rsp), %r9    # r9 = A
    movq 56(%rsp), %r8    # r8 = B
    movq 64(%rsp), %rbp   # rbp = F
    movq 72(%rsp), %rsi   # rsi = C
    movq 80(%rsp), %rdi   # rdi = D
    movq 88(%rsp), %rdx   # rdx = G

    # ============================================================
    # Step 1: Compute E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # E is at r10. A at r9, B at r8.
    # Loop order: i (0..ni-1), k (0..nk-1), j (0..nj-1, step 4)
    # ============================================================
    xorq %rax, %rax               # i = 0
.loop_i_1:
    cmpq %r14, %rax
    jge .done_step1

    # Initialize E row i to zero
    xorq %rbx, %rbx               # j = 0
.init_E_row:
    cmpq %r15, %rbx
    jge .init_E_done
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rax, %rcx
    imulq %r15, %rcx              # i * nj
    addq %rbx, %rcx               # i*nj + j
    vmovupd %ymm0, (%r10,%rcx,8)
    addq $4, %rbx
    jmp .init_E_row
.init_E_done:

    xorq %rcx, %rcx               # k = 0
.loop_k_1:
    cmpq %r12, %rcx
    jge .next_i_1

    # Load A[i][k] (scalar) and broadcast
    movq %rax, %rdi
    imulq %r12, %rdi              # i * nk
    addq %rcx, %rdi               # i*nk + k
    vmovsd (%r9,%rdi,8), %xmm2    # Load A[i][k]
    vbroadcastsd %xmm2, %ymm2     # Broadcast to 4 lanes

    # Prefetch B row base for this k
    movq %rcx, %rdi
    imulq %r15, %rdi              # k * nj

    xorq %rbx, %rbx               # j = 0
.loop_j_1:
    cmpq %r15, %rbx
    jge .next_k_1

    # Load B[k][j:j+4] (vector)
    movq %rdi, %rsi
    addq %rbx, %rsi               # k*nj + j
    vmovupd (%r8,%rsi,8), %ymm3   # Load 4 doubles from B row k

    # Load current E[i][j:j+4]
    movq %rax, %rsi
    imulq %r15, %rsi              # i * nj
    addq %rbx, %rsi               # i*nj + j
    vmovupd (%r10,%rsi,8), %ymm0

    # FMA: E += A * B
    vfmadd231pd %ymm3, %ymm2, %ymm0

    # Store E[i][j:j+4]
    vmovupd %ymm0, (%r10,%rsi,8)

    addq $4, %rbx                 # j += 4
    jmp .loop_j_1

.next_k_1:
    incq %rcx
    jmp .loop_k_1

.next_i_1:
    incq %rax
    jmp .loop_i_1

.done_step1:

    # ============================================================
    # Step 2: Compute F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # F is at rbp. C at rsi, D at rdi.
    # Loop order: i (0..nj-1), k (0..nm-1), j (0..nl-1, step 4)
    # ============================================================
    xorq %rax, %rax               # i = 0 (row of C/F)
.loop_i_2:
    cmpq %r15, %rax               # cmp ni -> nj
    jge .done_step2

    # Initialize F row i to zero
    xorq %rbx, %rbx               # j = 0
.init_F_row:
    cmpq %r13, %rbx               # cmp nj -> nl
    jge .init_F_done
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rax, %rcx
    imulq %r13, %rcx              # i * nl
    addq %rbx, %rcx               # i*nl + j
    vmovupd %ymm0, (%rbp,%rcx,8)
    addq $4, %rbx
    jmp .init_F_row
.init_F_done:

    xorq %rcx, %rcx               # k = 0
.loop_k_2:
    cmpq %r11, %rcx               # cmp nk -> nm
    jge .next_i_2

    # Load C[i][k]
    movq %rax, %r10               # temp (r10 was E, now free)
    imulq %r11, %r10              # i * nm
    addq %rcx, %r10
    vmovsd (%rsi,%r10,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Prefetch D row base for this k
    movq %rcx, %r10
    imulq %r13, %r10              # k * nl

    xorq %rbx, %rbx               # j = 0
.loop_j_2:
    cmpq %r13, %rbx               # cmp nj -> nl
    jge .next_k_2

    # Load D[k][j:j+4]
    movq %r10, %r11
    addq %rbx, %r11               # k*nl + j
    vmovupd (%rdi,%r11,8), %ymm3

    # Load current F[i][j:j+4]
    movq %rax, %r11
    imulq %r13, %r11              # i * nl
    addq %rbx, %r11               # i*nl + j
    vmovupd (%rbp,%r11,8), %ymm0

    # FMA: F += C * D
    vfmadd231pd %ymm3, %ymm2, %ymm0

    # Store F[i][j:j+4]
    vmovupd %ymm0, (%rbp,%r11,8)

    addq $4, %rbx
    jmp .loop_j_2

.next_k_2:
    incq %rcx
    jmp .loop_k_2

.next_i_2:
    incq %rax
    jmp .loop_i_2

.done_step2:

    # ============================================================
    # Step 3: Compute G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # G is at rdx. E at r10, F at rbp.
    # Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1, step 4)
    # ============================================================
    xorq %rax, %rax               # i = 0
.loop_i_3:
    cmpq %r14, %rax
    jge .done_step3

    # Initialize G row i to zero
    xorq %rbx, %rbx               # j = 0
.init_G_row:
    cmpq %r13, %rbx
    jge .init_G_done
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rax, %rcx
    imulq %r13, %rcx              # i * nl
    addq %rbx, %rcx               # i*nl + j
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq $4, %rbx
    jmp .init_G_row
.init_G_done:

    xorq %rcx, %rcx               # k = 0
.loop_k_3:
    cmpq %r15, %rcx
    jge .next_i_3

    # Load E[i][k]
    movq %rax, %rsi
    imulq %r15, %rsi              # i * nj
    addq %rcx, %rsi
    vmovsd (%r10,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Prefetch F row base for this k
    movq %rcx, %rsi
    imulq %r13, %rsi              # k * nl

    xorq %rbx, %rbx               # j = 0
.loop_j_3:
    cmpq %r13, %rbx
    jge .next_k_3

    # Load F[k][j:j+4]
    movq %rsi, %rdi
    addq %rbx, %rdi               # k*nl + j
    vmovupd (%rbp,%rdi,8), %ymm3

    # Load current G[i][j:j+4]
    movq %rax, %rdi
    imulq %r13, %rdi              # i * nl
    addq %rbx, %rdi               # i*nl + j
    vmovupd (%rdx,%rdi,8), %ymm0

    # FMA: G += E * F
    vfmadd231pd %ymm3, %ymm2, %ymm0

    # Store G[i][j:j+4]
    vmovupd %ymm0, (%rdx,%rdi,8)

    addq $4, %rbx
    jmp .loop_j_3

.next_k_3:
    incq %rcx
    jmp .loop_k_3

.next_i_3:
    incq %rax
    jmp .loop_i_3

.done_step3:

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
