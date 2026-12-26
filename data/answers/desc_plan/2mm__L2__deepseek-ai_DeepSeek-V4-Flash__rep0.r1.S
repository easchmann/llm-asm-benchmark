    .text
    .globl mm2

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta in XMM8 and XMM9
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Load B, C, D from stack
    movq    16(%rbp), %r12   # r12 = B
    movq    24(%rbp), %r13   # r13 = C
    movq    32(%rbp), %r14   # r14 = D

    # Save nl in r15 (we'll use it later)
    movq    %rcx, %r15       # r15 = nl

    # Phase 1: tmp = alpha * A * B
    # rdi = ni, rsi = nj, rdx = nk
    # r8 = tmp, r9 = A
    xorl    %ebx, %ebx       # i = 0
.Lout_i:
    cmpq    %rdi, %rbx       # i < ni
    jge     .Ldone_i

    xorl    %r10d, %r10d     # j = 0
.Lmid_j:
    cmpq    %rsi, %r10       # j < nj
    jge     .Ldone_j

    # scalar dot product
    pxor    %xmm10, %xmm10   # sum = 0.0
    xorl    %eax, %eax       # k = 0
.Lin_k:
    cmpq    %rdx, %rax       # k < nk
    jge     .Ldone_k

    # address of A[i][k] = r9 + (i*nk + k)*8
    movq    %rbx, %rcx       # rcx = i
    imulq   %rdx, %rcx       # rcx = i*nk
    addq    %rax, %rcx       # rcx = i*nk + k
    shlq    $3, %rcx         # rcx = (i*nk + k)*8
    movq    %r9, %r11        # r11 = A
    addq    %rcx, %r11       # r11 = &A[i][k]
    vmovsd  (%r11), %xmm1    # xmm1 = A[i][k]

    # address of B[k][j] = r12 + (k*nj + j)*8
    movq    %rax, %rcx       # rcx = k
    imulq   %rsi, %rcx       # rcx = k*nj
    addq    %r10, %rcx       # rcx = k*nj + j
    shlq    $3, %rcx         # rcx = (k*nj + j)*8
    movq    %r12, %r11       # r11 = B
    addq    %rcx, %r11       # r11 = &B[k][j]
    vmovsd  (%r11), %xmm2    # xmm2 = B[k][j]

    vfmadd231sd %xmm1, %xmm2, %xmm10  # sum += A[i][k]*B[k][j]

    incq    %rax             # k++
    jmp     .Lin_k
.Ldone_k:
    # tmp[i][j] = alpha * sum
    # address = r8 + (i*nj + j)*8
    movq    %rbx, %rcx       # rcx = i
    imulq   %rsi, %rcx       # rcx = i*nj
    addq    %r10, %rcx       # rcx = i*nj + j
    shlq    $3, %rcx         # rcx = (i*nj + j)*8
    movq    %r8, %r11        # r11 = tmp
    addq    %rcx, %r11       # r11 = &tmp[i][j]
    vmulsd  %xmm8, %xmm10, %xmm0  # xmm0 = alpha*sum
    vmovsd  %xmm0, (%r11)    # tmp[i][j] = alpha*sum

    incq    %r10             # j++
    jmp     .Lmid_j
.Ldone_j:
    incq    %rbx             # i++
    jmp     .Lout_i
.Ldone_i:

    # Phase 2: D = tmp*C + beta*D
    # rdi = ni, rsi = nj, r15 = nl
    # r8 = tmp, r13 = C, r14 = D
    xorl    %ebx, %ebx       # i = 0
.L2_outer_i:
    cmpq    %rdi, %rbx       # i < ni
    jge     .L2_done_i

    # Process vector blocks of l in steps of 4
    xorl    %eax, %eax       # l_block = 0
    movq    %r15, %r12       # r12 = nl (copy for loop limit)
    shrq    $2, %r12         # r12 = nl/4

    # vector loop
.L2_vec_l:
    cmpq    %r12, %rax       # l_block < nl/4
    jge     .L2_tail

    # acc = 0 vector
    vxorps  %ymm10, %ymm10, %ymm10

    # l = l_block*4
    movq    %rax, %rdx       # rdx = l_block
    shlq    $2, %rdx         # rdx = l_block*4

    xorl    %r11d, %r11d     # j = 0
.L2_vec_j:
    cmpq    %rsi, %r11       # j < nj
    jge     .L2_vec_done_j

    # load tmp[i][j]
    movq    %rbx, %rcx       # rcx = i
    imulq   %rsi, %rcx       # rcx = i*nj
    addq    %r11, %rcx       # rcx = i*nj + j
    shlq    $3, %rcx         # rcx = (i*nj+j)*8
    movq    %r8, %r10        # r10 = tmp
    addq    %rcx, %r10       # r10 = &tmp[i][j]
    vmovsd  (%r10), %xmm0    # xmm0 = tmp[i][j]
    vbroadcastsd %xmm0, %ymm1 # ymm1 = {tmp[i][j], ...}

    # load C[j][l..l+3]
    movq    %r11, %rcx       # rcx = j
    imulq   %r15, %rcx       # rcx = j*nl
    addq    %rdx, %rcx       # rcx = j*nl + l
    shlq    $3, %rcx         # rcx = (j*nl + l)*8
    movq    %r13, %r10       # r10 = C
    addq    %rcx, %r10       # r10 = &C[j][l]
    vmovupd (%r10), %ymm2    # ymm2 = C[j][l..l+3]

    vfmadd231pd %ymm1, %ymm2, %ymm10  # acc += tmp[i][j] * C[j][l..l+3]

    incq    %r11             # j++
    jmp     .L2_vec_j
.L2_vec_done_j:
    # D[i][l..l+3] = acc + beta * D_orig[i][l..l+3]
    movq    %rbx, %rcx       # rcx = i
    imulq   %r15, %rcx       # rcx = i*nl
    addq    %rdx, %rcx       # rcx = i*nl + l
    shlq    $3, %rcx         # rcx = (i*nl + l)*8
    movq    %r14, %r10       # r10 = D
    addq    %rcx, %r10       # r10 = &D[i][l]
    vmovupd (%r10), %ymm3    # ymm3 = D_orig[i][l..l+3]
    vbroadcastsd %xmm9, %ymm4 # ymm4 = beta
    vmulpd  %ymm4, %ymm3, %ymm3  # ymm3 = beta*D_orig
    vaddpd  %ymm3, %ymm10, %ymm5  # ymm5 = acc + beta*D_orig
    vmovupd %ymm5, (%r10)    # store

    incq    %rax             # l_block++
    jmp     .L2_vec_l

    # scalar tail for remaining l values
.L2_tail:
    # l = (nl/4)*4
    movq    %r15, %rcx       # rcx = nl
    andq    $-4, %rcx        # rcx = nl & ~3  (floor to multiple of 4)
    movq    %rcx, %rax       # l = rcx
.L2_tail_l:
    cmpq    %r15, %rax       # l < nl
    jge     .L2_done_i_tail

    # sum = 0
    vxorpd  %xmm10, %xmm10, %xmm10

    xorl    %r11d, %r11d     # j = 0
.L2_tail_j:
    cmpq    %rsi, %r11       # j < nj
    jge     .L2_tail_done_j

    # load tmp[i][j]
    movq    %rbx, %rcx       # rcx = i
    imulq   %rsi, %rcx       # rcx = i*nj
    addq    %r11, %rcx       # rcx = i*nj + j
    shlq    $3, %rcx         # rcx = (i*nj+j)*8
    movq    %r8, %r10        # r10 = tmp
    addq    %rcx, %r10       # r10 = &tmp[i][j]
    vmovsd  (%r10), %xmm1    # xmm1 = tmp[i][j]

    # load C[j][l]
    movq    %r11, %rcx       # rcx = j
    imulq   %r15, %rcx       # rcx = j*nl
    addq    %rax, %rcx       # rcx = j*nl + l
    shlq    $3, %rcx         # rcx = (j*nl + l)*8
    movq    %r13, %r10       # r10 = C
    addq    %rcx, %r10       # r10 = &C[j][l]
    vmovsd  (%r10), %xmm2    # xmm2 = C[j][l]

    vfmadd231sd %xmm1, %xmm2, %xmm10  # sum += tmp[i][j]*C[j][l]

    incq    %r11             # j++
    jmp     .L2_tail_j
.L2_tail_done_j:
    # D[i][l] = sum + beta * D_orig[i][l]
    movq    %rbx, %rcx       # rcx = i
    imulq   %r15, %rcx       # rcx = i*nl
    addq    %rax, %rcx       # rcx = i*nl + l
    shlq    $3, %rcx         # rcx = (i*nl + l)*8
    movq    %r14, %r10       # r10 = D
    addq    %rcx, %r10       # r10 = &D[i][l]
    vmovsd  (%r10), %xmm3    # xmm3 = D_orig[i][l]
    vmulsd  %xmm9, %xmm3, %xmm3  # beta * D_orig
    vaddsd  %xmm10, %xmm3, %xmm4  # sum + beta*D_orig
    vmovsd  %xmm4, (%r10)    # store

    incq    %rax             # l++
    jmp     .L2_tail_l
.L2_done_i_tail:
    incq    %rbx             # i++
    jmp     .L2_outer_i
.L2_done_i:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
