.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rax          # extra alignment / scratch
    subq $8, %rsp       # ensure 16-byte alignment (we have 7 pushes = 56 bytes from original rsp)

    # At this point, the original stack pointer (entry) is at %rbp + 8
    # Because: push rbp makes rsp point to saved rbp, then mov rsp,rbp
    # So %rbp points to the saved rbp value, which is the caller's rsp.
    # The return address is at 8(%rbp).
    # Stack arguments (B, C, D) are at 16(%rbp), 24(%rbp), 32(%rbp)

    # Save all arguments to local variables
    movq %rdi,  -16(%rbp)    # ni
    movq %rsi,  -24(%rbp)    # nj
    movq %rdx,  -32(%rbp)    # nk
    movq %rcx,  -40(%rbp)    # nl
    movsd %xmm0, -48(%rbp)   # alpha
    movsd %xmm1, -56(%rbp)   # beta
    movq %r8,   -64(%rbp)    # tmp
    movq %r9,   -72(%rbp)    # A
    movq 16(%rbp), -80(%rbp) # B
    movq 24(%rbp), -88(%rbp) # C
    movq 32(%rbp), -96(%rbp) # D

    # Load pointers into registers for faster access
    movq -64(%rbp), %r10    # tmp
    movq -72(%rbp), %r11    # A
    movq -80(%rbp), %r12    # B
    movq -88(%rbp), %r13    # C
    movq -96(%rbp), %r14    # D
    movsd -48(%rbp), %xmm7  # alpha
    movsd -56(%rbp), %xmm6  # beta

    # ============================================================
    # Part 1: tmp = alpha * A * B
    # ============================================================
    # tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    # A is ni x nk, row-major: A[i][k] at A + i*nk + k
    # B is nk x nj, row-major: B[k][j] at B + k*nj + j
    # tmp is ni x nj, row-major: tmp[i][j] at tmp + i*nj + j

    movq $0, %r15
.L1_i:
    movq -16(%rbp), %rax    # ni
    cmpq %r15, %rax
    jge .L1_i_end

    # Compute row offset for A: i * nk
    movq -32(%rbp), %rax    # nk
    imulq %r15, %rax
    leaq (%r11, %rax, 8), %r13   # r13 = A + i*nk*8 (pointer to row i of A)

    # Compute row offset for tmp: i * nj
    movq -24(%rbp), %rax    # nj
    imulq %r15, %rax
    leaq (%r10, %rax, 8), %rax  # rax = tmp + i*nj*8 (pointer to row i of tmp)

    movq $0, %rdx
.L1_j:
    movq -24(%rbp), %rcx    # nj
    cmpq %rdx, %rcx
    jge .L1_j_end

    # acc = 0
    xorpd %xmm0, %xmm0

    # k inner loop: for k = 0 to nk-1
    movq $0, %rsi
.L1_k:
    movq -32(%rbp), %rax    # nk
    cmpq %rsi, %rax
    jge .L1_k_end

    # A[i][k] = A_row + k*8
    leaq (%r13, %rsi, 8), %rax
    movsd (%rax), %xmm1

    # B[k][j] = B + k*nj*8 + j*8
    movq -24(%rbp), %rax    # nj
    imulq %rsi, %rax        # k * nj
    leaq (%r12, %rax, 8), %rax  # B + k*nj*8
    leaq (%rax, %rdx, 8), %rax  # + j*8
    movsd (%rax), %xmm2

    # acc += alpha * A[i][k] * B[k][j]
    mulsd %xmm1, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0

    incq %rsi
    jmp .L1_k
.L1_k_end:

    # Store tmp[i][j]
    movq -24(%rbp), %rax    # nj
    imulq %r15, %rax
    leaq (%r10, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movsd %xmm0, (%rax)

    incq %rdx
    jmp .L1_j
.L1_j_end:

    incq %r15
    jmp .L1_i
.L1_i_end:

    # ============================================================
    # Part 2: D = beta * D + tmp * C
    # ============================================================
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # tmp is ni x nj, row-major: tmp[i][k] at tmp + i*nj + k
    # C is nj x nl, row-major: C[k][j] at C + k*nl + j
    # D is ni x nl, row-major: D[i][j] at D + i*nl + j

    movq $0, %r15
.L2_i:
    movq -16(%rbp), %rax    # ni
    cmpq %r15, %rax
    jge .L2_i_end

    # tmp_row pointer: tmp + i*nj
    movq -24(%rbp), %rax    # nj
    imulq %r15, %rax
    leaq (%r10, %rax, 8), %r13   # r13 = tmp + i*nj*8

    # D_row pointer: D + i*nl
    movq -40(%rbp), %rax    # nl
    imulq %r15, %rax
    leaq (%r14, %rax, 8), %rax  # rax = D + i*nl*8
    movq %rax, -104(%rbp)   # save D_row

    movq $0, %rdx
.L2_j:
    movq -40(%rbp), %rcx    # nl
    cmpq %rdx, %rcx
    jge .L2_j_end

    # D[i][j] address
    movq -104(%rbp), %rax   # D_row
    leaq (%rax, %rdx, 8), %rax
    movq %rax, -108(%rbp)   # save D_ij

    # Load D[i][j] and multiply by beta
    movq -108(%rbp), %rax
    movsd (%rax), %xmm0
    mulsd %xmm6, %xmm0

    # k inner loop: for k = 0 to nj-1
    movq $0, %rsi
.L2_k:
    movq -24(%rbp), %rax    # nj
    cmpq %rsi, %rax
    jge .L2_k_end

    # tmp[i][k] = tmp_row + k*8
    leaq (%r13, %rsi, 8), %rax
    movsd (%rax), %xmm1

    # C[k][j] = C + k*nl*8 + j*8
    movq -40(%rbp), %rax    # nl
    imulq %rsi, %rax        # k * nl
    leaq (%r12, %rax, 8), %rax  # C + k*nl*8  -- WAIT, this should be r13 for C, not r12
    # Let me fix: r13 was overwritten. Let me reload C pointer.
    # Actually, I used r13 for tmp_row. Let me use a different approach.

    # Let me reload C pointer
    movq -88(%rbp), %rax    # C pointer
    imulq %rsi, %rax        # need to multiply by nl first
    # Oops, I overwrote rax. Let me redo this more carefully.

    # Let me restart the C[k][j] computation:
    movq -88(%rbp), %rbx    # C
    movq -40(%rbp), %rax    # nl
    imulq %rsi, %rax        # k * nl
    leaq (%rbx, %rax, 8), %rax  # C + k*nl*8
    leaq (%rax, %rdx, 8), %rax  # + j*8
    movsd (%rax), %xmm2

    # acc += tmp[i][k] * C[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rsi
    jmp .L2_k
.L2_k_end:

    # Store D[i][j]
    movq -108(%rbp), %rax
    movsd %xmm0, (%rax)

    incq %rdx
    jmp .L2_j
.L2_j_end:

    incq %r15
    jmp .L2_i
.L2_i_end:

    # Epilogue
    addq $8, %rsp
    popq %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
