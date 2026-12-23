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
    subq $8, %rsp           # align stack to 16 after 6 pushes (48) + 8 = 56

    # Load B, C, D from stack
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %r12      # D

    # Save loop bounds for later (we will reload them if needed)
    # We will use rdi=ni, rsi=nj, rdx=nk, rcx=nl

    # Phase 1: tmp = alpha * A * B
    # rdi = ni, rsi = nj, rdx = nk
    xorl %ebx, %ebx          # i = 0
.L1_outer:
    cmpq %rdi, %rbx
    jge .L1_done

    # r13 = tmp + i * 8*nj
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r13  # r13 = tmp row i

    # r14 = A + i * 8*nk
    movq %rbx, %rax
    imulq %rdx, %rax
    leaq (%r9,%rax,8), %r14  # r14 = A row i

    # Zero tmp row
    xorl %eax, %eax
    movq %rsi, %rcx         # nj
    shrq $2, %rcx           # nj/4
    testq %rcx, %rcx
    jz .L1_zero_tail
    vxorpd %ymm4, %ymm4, %ymm4
.L1_zero_vec:
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .L1_zero_vec
.L1_zero_tail:
    movq %rsi, %rcx
    andq $3, %rcx
    jz .L1_zero_done
.L1_zero_scalar:
    movq $0, (%r13,%rax,8)
    incq %rax
    decq %rcx
    jnz .L1_zero_scalar
.L1_zero_done:

    # k loop: rbp = k
    xorl %ebp, %ebp
.L1_k_loop:
    cmpq %rdx, %rbp
    jge .L1_k_done

    # s = alpha * A[i][k]
    movq (%r14,%rbp,8), %xmm2   # A[i][k]
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2  # s broadcast in ymm2

    # r15 = B + k * 8*nj
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r10,%rax,8), %r15

    # j loop (vector part): j from 0 to nj-4, step 4
    movq %rsi, %r9           # nj
    andq $-4, %r9            # nj & -4
    xorl %eax, %eax          # j = 0
.L1_j_vec:
    cmpq %r9, %rax
    jge .L1_j_tail
    vmovupd (%r15,%rax,8), %ymm4   # B[k][j..j+3]
    vmovupd (%r13,%rax,8), %ymm5   # tmp[i][j..j+3]
    vfmadd231pd %ymm2, %ymm4, %ymm5  # tmp += s * B
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_vec

.L1_j_tail:
    # scalar tail
.L1_j_scalar:
    cmpq %rsi, %rax
    jge .L1_j_done
    movsd (%r15,%rax,8), %xmm4
    vmovddup %xmm4, %xmm4    # broadcast to lower 2, but we'll just use scalar
    vmulpd %xmm2, %xmm4, %xmm4
    movsd (%r13,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_scalar
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop
.L1_k_done:

    incq %rbx
    jmp .L1_outer
.L1_done:

    # Phase 2: D = beta * D + tmp * C
    # rdi=ni, rsi=nj, rcx=nl ?
    # We saved rcx (nl) before, but it was clobbered? Actually we saved rcx at entry, it's still in rcx.
    xorl %ebx, %ebx          # i = 0
.L2_outer:
    cmpq %rdi, %rbx
    jge .L2_done

    # r13 = tmp + i * 8*nj
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r13

    # r14 = D + i * 8*nl
    movq %rbx, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %r14

    # Scale D row by beta (vector + scalar)
    vbroadcastsd %xmm1, %ymm3   # beta broadcast
    xorl %eax, %eax
    movq %rcx, %rdx             # nl
    shrq $2, %rdx
    testq %rdx, %rdx
    jz .L2_scale_tail
.L2_scale_vec:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    decq %rdx
    jnz .L2_scale_vec
.L2_scale_tail:
    movq %rcx, %rdx
    andq $3, %rdx
    jz .L2_scale_done
.L2_scale_scalar:
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    decq %rdx
    jnz .L2_scale_scalar
.L2_scale_done:

    # j loop: rbp = j
    xorl %ebp, %ebp
.L2_j_loop:
    cmpq %rsi, %rbp
    jge .L2_j_done

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r15 = C + j * 8*nl
    movq %rbp, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r15

    # l loop (vector): l from 0 to nl-4
    movq %rcx, %r9           # nl
    andq $-4, %r9
    xorl %eax, %eax
.L2_l_vec:
    cmpq %r9, %rax
    jge .L2_l_tail
    vmovupd (%r15,%rax,8), %ymm4   # C[j][l..l+3]
    vmovupd (%r14,%rax,8), %ymm5   # D[i][l..l+3]
    vfmadd231pd %ymm2, %ymm4, %ymm5  # D += tmp * C
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_tail:
.L2_l_scalar:
    cmpq %rcx, %rax
    jge .L2_l_done
    movsd (%r15,%rax,8), %xmm4
    vmovddup %xmm4, %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    movsd (%r14,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_l_done:

    incq %rbp
    jmp .L2_j_loop
.L2_j_done:

    incq %rbx
    jmp .L2_outer
.L2_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
