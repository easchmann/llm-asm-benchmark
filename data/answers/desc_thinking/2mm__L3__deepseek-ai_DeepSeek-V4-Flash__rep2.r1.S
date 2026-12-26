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
    subq $40, %rsp

    # Save arguments
    movq %rdi, 0(%rsp)    # ni
    movq %rsi, 8(%rsp)    # nj
    movq %rdx, 16(%rsp)   # nk
    movq %rcx, 24(%rsp)   # nl
    movsd %xmm0, 32(%rsp) # alpha
    movsd %xmm1, 40(%rsp) # beta

    # Load matrix pointers
    movq 56(%rsp), %rbx   # B  (after 8(%rsp) for tmp, 48 for A)
    movq 64(%rsp), %rbp   # C
    movq 72(%rsp), %r10   # D

    # Actually let's re-read the calling convention:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
    # then stack: tmp (at 8(%rsp)), A (16(%rsp)), B (24(%rsp)), C (32(%rsp)), D (40(%rsp))
    # But we already used rsp for locals. Let's use fixed offsets:

    # Redo: 
    # Stack layout after our subq:
    # 0(%rsp) = ni (saved)
    # 8(%rsp) = nj
    # 16(%rsp) = nk
    # 24(%rsp) = nl
    # 32(%rsp) = alpha
    # 40(%rsp) = beta
    # 48(%rsp) = saved rbx? No, we used pushq before subq, so:
    # After pushq %rbx (8 bytes), pushq %rbp (8), pushq %r12 (8), pushq %r13 (8), pushq %r14 (8), pushq %r15 (8) = 48 bytes pushed, then subq $40 => rsp points to our local area.
    # The original stack pointer before any pushes was at rsp+48+40 = rsp+88.
    # So:
    # 48(%rsp) = tmp
    # 56(%rsp) = A
    # 64(%rsp) = B
    # 72(%rsp) = C
    # 80(%rsp) = D

    movq 48(%rsp), %r8    # tmp
    movq 56(%rsp), %r9    # A
    movq 64(%rsp), %rbx   # B
    movq 72(%rsp), %rbp   # C
    movq 80(%rsp), %r10   # D

    # Step 1: tmp = A*B
    movq 0(%rsp), %r12    # ni
    movq 8(%rsp), %r13    # nj
    movq 16(%rsp), %r14   # nk

    xorl %r11d, %r11d      # i = 0
.L_loop_i:
    cmpq %r12, %r11
    jge .L_done_ab
    xorl %r15d, %r15d      # j = 0
.L_loop_j:
    cmpq %r13, %r15
    jge .L_next_i

    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorl %ecx, %ecx             # k = 0
.L_loop_k:
    cmpq %r14, %rcx
    jge .L_store_tmp

    # A[i][k] = A[ i*nk + k ]
    movq %r11, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd (%r9,%rax), %xmm1

    # B[k][j] = B[ k*nj + j ]
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r15, %rax
    shlq $3, %rax
    movsd (%rbx,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .L_loop_k

.L_store_tmp:
    # tmp[i][j] = sum
    movq %r11, %rax
    imulq %r13, %rax
    addq %r15, %rax
    shlq $3, %rax
    movsd %xmm0, (%r8,%rax)

    incq %r15
    jmp .L_loop_j
.L_next_i:
    incq %r11
    jmp .L_loop_i
.L_done_ab:

    # Step 2: scale tmp by alpha
    movsd 32(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm1
    movq %r8, %rax
    movq %r12, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx      # byte count = ni*nj*8
    xorl %edx, %edx
.L_scale:
    cmpq %rcx, %rdx
    jge .L_scale_done
    vmovupd (%rax,%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rdx)
    addq $32, %rdx
    jmp .L_scale
.L_scale_done:

    # Step 3: D = beta*D + tmp*C
    movq 24(%rsp), %r15   # nl
    xorl %r11d, %r11d      # i
.L2_loop_i:
    cmpq %r12, %r11
    jge .L_done
    xorl %r14d, %r14d      # l
.L2_loop_l:
    cmpq %r15, %r14
    jge .L2_next_i

    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorl %r13d, %r13d      # j
.L2_loop_j:
    movq 8(%rsp), %rax     # nj
    cmpq %rax, %r13
    jge .L2_store

    # tmp[i][j] = tmp[ i*nj + j ]
    movq %r11, %rax
    imulq 8(%rsp), %rax    # i*nj
    addq %r13, %rax
    shlq $3, %rax
    movsd (%r8,%rax), %xmm1

    # C[j][l] = C[ j*nl + l ]
    movq %r13, %rax
    imulq %r15, %rax       # j*nl
    addq %r14, %rax
    shlq $3, %rax
    movsd (%rbp,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r13
    jmp .L2_loop_j

.L2_store:
    # D[i][l] = beta*D[i][l] + sum
    movq %r11, %rax
    imulq %r15, %rax
    addq %r14, %rax
    shlq $3, %rax
    movsd (%r10,%rax), %xmm1   # D_val
    movsd 40(%rsp), %xmm2      # beta
    vmulsd %xmm1, %xmm2, %xmm1 # beta*D
    vaddsd %xmm0, %xmm1, %xmm1 # + sum
    movsd %xmm1, (%r10,%rax)   # store back

    incq %r14
    jmp .L2_loop_l
.L2_next_i:
    incq %r11
    jmp .L2_loop_i
.L_done:

    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
