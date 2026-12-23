# mm2: D = beta*D + (alpha * A * B) * C
# System V x86-64 calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8   = tmp
#   r9   = A
#   stack[0] = B
#   stack[8] = C
#   stack[16] = D

.text
.globl mm2
.type mm2, @function

mm2:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Retrieve stack arguments: B, C, D
    # At function entry (before any pushes), rsp pointed to B.
    # We pushed rbp (1), then rbx, r12, r13, r14, r15 (5 more) = 6 pushes = 48 bytes
    # Then subq $16, %rsp
    # So current rsp is 48+16 = 64 bytes below entry rsp
    # Entry rsp:
    #   +0: B (r12)
    #   +8: C (r13)
    #   +16: D (r14)
    # Current rsp + 64 = entry rsp
    # So:
    movq    64(%rsp), %r12   # B
    movq    72(%rsp), %r13   # C
    movq    80(%rsp), %r14   # D

    # Now:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r12 = B, r13 = C, r14 = D

    # Phase 1: tmp = alpha * (A @ B)
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    xorq    %r10, %r10       # i = 0

.i1:
    cmpq    %rdi, %r10
    jge     .i1_done

    # Precompute A row base: r9 + i*nk*8
    movq    %r10, %rbx
    imulq   %rdx, %rbx
    leaq    (%r9, %rbx, 8), %r15  # pointer to A[i][0]

    xorq    %r11, %r11       # j = 0
.j1:
    cmpq    %rsi, %r11
    jge     .j1_done

    # Compute dot product for (i, j)
    xorq    %rax, %rax       # k = 0
    xorps   %xmm2, %xmm2

.k1:
    cmpq    %rdx, %rax
    jge     .k1_done

    # A[i][k]: at r15 + k*8
    movsd   (%r15, %rax, 8), %xmm3

    # B[k][j]: offset = k*nj + j, addr = r12 + offset*8
    movq    %rax, %rbx
    imulq   %rsi, %rbx
    addq    %r11, %rbx
    mulsd   (%r12, %rbx, 8), %xmm3

    addsd   %xmm3, %xmm2

    incq    %rax
    jmp     .k1
.k1_done:
    # tmp[i][j] = alpha * acc
    mulsd   %xmm0, %xmm2

    # Store to tmp[i*nj + j]
    movq    %r10, %rbx
    imulq   %rsi, %rbx
    addq    %r11, %rbx
    movsd   %xmm2, (%r8, %rbx, 8)

    incq    %r11
    jmp     .j1
.j1_done:
    incq    %r10
    jmp     .i1
.i1_done:

    # Phase 2: D = beta * D + tmp @ C
    # D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
    xorq    %r10, %r10       # i = 0
.i2:
    cmpq    %rdi, %r10
    jge     .i2_done

    # Precompute tmp row base: r8 + i*nj*8
    movq    %r10, %rbx
    imulq   %rsi, %rbx
    leaq    (%r8, %rbx, 8), %r15  # pointer to tmp[i][0]

    xorq    %r11, %r11       # j = 0
.j2:
    cmpq    %rcx, %r11
    jge     .j2_done

    xorq    %rax, %rax       # k = 0
    xorps   %xmm2, %xmm2

.k2:
    cmpq    %rsi, %rax
    jge     .k2_done

    # tmp[i*nj + k]: at r15 + k*8
    movsd   (%r15, %rax, 8), %xmm3

    # C[k*nl + j]: offset = k*nl + j, addr = r13 + offset*8
    movq    %rax, %rbx
    imulq   %rcx, %rbx
    addq    %r11, %rbx
    mulsd   (%r13, %rbx, 8), %xmm3

    addsd   %xmm3, %xmm2

    incq    %rax
    jmp     .k2
.k2_done:
    # D[i*nl + j] = beta * D[i][j] + acc
    movq    %r10, %rbx
    imulq   %rcx, %rbx
    addq    %r11, %rbx
    movsd   (%r14, %rbx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rbx, 8)

    incq    %r11
    jmp     .j2
.j2_done:
    incq    %r10
    jmp     .i2
.i2_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
