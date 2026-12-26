    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # tmp
    movq %r9, %rbp           # A

    # Load stack args
    movq 8(%rsp), %rdi       # B
    movq 16(%rsp), %rsi      # C
    movq 24(%rsp), %rdx      # D

    # Save these pointers in callee-saved regs
    # rdi = B, rsi = C, rdx = D
    # We'll re-use r12..r15 for dims, so keep pointers in rbx, rbp, rdi, rsi, rdx
    # but rdi, rsi, rdx are caller-saved; we must move them to callee-saved
    # Use: r8 = B, r9 = C, r10 = D (but r10 is caller-saved).
    # Better: push additional saved regs? We have enough:
    # rbx = tmp, rbp = A, r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # Use rdi = B, rsi = C, rdx = D, but we'll preserve them on stack if needed.
    # Simpler: store B,C,D on stack and reload later.

    pushq %rdi               # B
    pushq %rsi               # C
    pushq %rdx               # D

    # rdi, rsi, rdx free now.

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #       acc = 0
    #       for k in 0..nk-1:
    #           acc += alpha * A[i*nk+k] * B[k*nj+j]
    #       tmp[i*nj+j] = acc

    xorl %r8d, %r8d         # i = 0
.L1_outer_i:
    cmpq %r12, %r8
    jge .L1_done

    # Compute A_row = A + i*nk*8
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%rbp,%rax,8), %r9   # r9 = A + i*nk*8

    # tmp_row = tmp + i*nj*8
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r10  # r10 = tmp + i*nj*8

    # j = 0
    xorl %r11d, %r11d
.L1_inner_j:
    cmpq %r13, %r11
    jge .L1_next_i

    # Check if we can do 4-wide vector on j
    movq %r13, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .L1_scalar_j

    # ---- vectorized j (4 at a time) ----
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0

    # k = 0
    xorl %ecx, %ecx
.L1_vec_k:
    cmpq %r14, %rcx
    jge .L1_vec_k_done

    # load alpha * A[i,k] scalar
    movq (%r9,%rcx,8), %rax
    vmovq %rax, %xmm1
    vmulsd %xmm2, %xmm1, %xmm1   # xmm2 = alpha (saved earlier)
    vbroadcastsd %xmm1, %ymm1

    # load B[k][j..j+3] contiguous
    movq 0(%rsp), %rdi           # B
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rdi,%rax,8), %rax
    vmovupd (%rax), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %rcx
    jmp .L1_vec_k
.L1_vec_k_done:

    # store tmp[i*nj+j .. j+3]
    vmovupd %ymm0, (%r10,%r11,8)
    addq $4, %r11
    jmp .L1_inner_j

.L1_scalar_j:
    # scalar j, at most 3 iterations
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx
.L1_scalar_k:
    cmpq %r14, %rcx
    jge .L1_scalar_k_done

    movq (%r9,%rcx,8), %rax
    vmovq %rax, %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    movq 0(%rsp), %rdi
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rdi,%rax,8), %rax
    vmovsd (%rax), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm0

    incq %rcx
    jmp .L1_scalar_k
.L1_scalar_k_done:

    vmovsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .L1_inner_j

.L1_next_i:
    incq %r8
    jmp .L1_outer_i
.L1_done:

    # ---------------- Phase 2: D = beta * D + tmp * C ----------------
    # Restore D from stack (top)
    movq 8(%rsp), %rdx   # D
    movq 0(%rsp), %rdi   # B (not needed but keep stack balanced)
    # We need C from stack (index 1? Actually we pushed B, C, D -> stack: [D, C, B] at offsets 0,8,16)
    # Wait: we pushed rdi (B), rsi (C), rdx (D) -> stack top is D, then C, then B.
    # So:
    movq 8(%rsp), %rsi   # C
    # Keep D in rdx

    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #       D[i*nl+j] = beta * D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]

    xorl %r8d, %r8d      # i = 0
.L2_outer_i:
    cmpq %r12, %r8
    jge .L2_done

    # tmp_row = tmp + i*nj*8
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r9   # r9 = tmp + i*nj*8

    # D_row = D + i*nl*8
    movq %r8, %rax
    imulq %r15, %rax
    leaq (%rdx,%rax,8), %r10  # r10 = D + i*nl*8

    # j = 0
    xorl %r11d, %r11d
.L2_inner_j:
    cmpq %r15, %r11
    jge .L2_next_i

    # Check if we can do 4-wide vector on j
    movq %r15, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .L2_scalar_j

    # ---- vectorized j ----
    # Load D[i][j..j+3]
    vmovupd (%r10,%r11,8), %ymm0

    # Multiply by beta
    vbroadcastsd %xmm1, %ymm1   # beta
    vmulpd %ymm1, %ymm0, %ymm0

    # k = 0
    xorl %ecx, %ecx
.L2_vec_k:
    cmpq %r13, %rcx
    jge .L2_vec_k_done

    # load tmp[i][k] scalar
    movq (%r9,%rcx,8), %rax
    vmovq %rax, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # load C[k][j..j+3]
    movq %rcx, %rax
    imulq %r15, %rax
    addq %r11, %rax
    leaq (%rsi,%rax,8), %rax
    vmovupd (%rax), %ymm3

    vfmadd231pd %ymm2, %ymm3, %ymm0

    incq %rcx
    jmp .L2_vec_k
.L2_vec_k_done:

    vmovupd %ymm0, (%r10,%r11,8)
    addq $4, %r11
    jmp .L2_inner_j

.L2_scalar_j:
    # scalar j
    vmovsd (%r10,%r11,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0

    xorl %ecx, %ecx
.L2_scalar_k:
    cmpq %r13, %rcx
    jge .L2_scalar_k_done

    movq (%r9,%rcx,8), %rax
    vmovq %rax, %xmm2
    movq %rcx, %rax
    imulq %r15, %rax
    addq %r11, %rax
    leaq (%rsi,%rax,8), %rax
    vmovsd (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0

    incq %rcx
    jmp .L2_scalar_k
.L2_scalar_k_done:

    vmovsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .L2_inner_j

.L2_next_i:
    incq %r8
    jmp .L2_outer_i
.L2_done:

    # Restore stack
    addq $24, %rsp   # remove pushed B,C,D

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
