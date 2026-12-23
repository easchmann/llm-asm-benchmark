.text
.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack offsets
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Phase 1: tmp = alpha * A * B
    # rbx = i, r13 = tmp row, r14 = A row, rbp = k, r15 = B row, rax = j
    xorl %ebx, %ebx            # i = 0

.Lp1_i:
    cmpq %rbx, %rdi            # if i >= ni, done
    jle .Lp1_done

    # r13 = tmp + i * nj * 8
    movq %r8, %r13
    imulq %rsi, %rbx           # rbx = i * nj
    leaq (%r8,%rbx,8), %r13
    # Restore rbx to i
    movq %rbx, %rsi            # save i*nj? We are overwriting rsi but rsi is nj! We'll keep i in rbx and reuse register carefully.
    movq %rdi, %rbx            # rbx = i (again from saved value)
    # Actually we need to keep rbx = i, rsi=nj; save i*nj separately.

    # Since rsi is nj and needed, we do:
    movq %rdi, %rbx            # i
    movq %rbx, %rax            # i
    imulq %rsi, %rax           # i*nj
    leaq (%r8,%rax,8), %r13    # tmp row

    # r14 = A + i * nk * 8
    movq %rdi, %rax
    imulq %rdx, %rax           # i*nk
    leaq (%r9,%rax,8), %r14

    # Zero tmp row: vector and scalar over nj
    xorl %eax, %eax
    movq %rsi, %rcx            # nj
    andq $-4, %rcx             # vector count
    xorps %ymm0, %ymm0
.Lp1_zero_vec:
    cmpq $0, %rcx
    je .Lp1_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jmp .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq %rsi, %rax
    jge .Lp1_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_zero_scalar
.Lp1_zero_done:

    # k loop: rbp = 0 to nk-1
    xorl %ebp, %ebp
.Lp1_k:
    cmpq %rdx, %rbp            # if k >= nk, done
    jge .Lp1_k_done

    # s = alpha * A[i][k]
    movq (%r14,%rbp,8), %xmm2
    vmulpd %xmm0, %xmm2, %xmm2 # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    # r15 = B + k * nj * 8
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r10,%rax,8), %r15

    # j loop vector part (j < nj & -4)
    xorl %eax, %eax
    movq %rsi, %rcx            # nj
    andq $-4, %rcx
.Lp1_j_vec:
    cmpq $0, %rcx
    je .Lp1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jmp .Lp1_j_vec
.Lp1_j_scalar:
    cmpq %rsi, %rax
    jge .Lp1_j_done
    movq (%r15,%rax,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    movq (%r13,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_j_scalar
.Lp1_j_done:

    incq %rbp
    addq $8, %r14              # A row moves to next k
    jmp .Lp1_k
.Lp1_k_done:

    incq %rbx
    # update tmp row pointer? We'll recompute each time so not needed.
    jmp .Lp1_i
.Lp1_done:

    # Phase 2: D = beta*D + tmp*C
    # rbx = i, r13 = tmp row, r14 = D row, rbp = j, r15 = C row, rax = l
    xorl %ebx, %ebx            # i = 0

    # Broadcast beta into ymm3
    vbroadcastsd %xmm1, %ymm3

.Lp2_i:
    cmpq %rdi, %rbx            # i >= ni?
    jge .Lp2_done

    # r13 = tmp row
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r13

    # r14 = D row
    movq %rbx, %rax
    imulq %rcx, %rax           # ni * nl? Wait rcx = nl
    leaq (%r12,%rax,8), %r14

    # Scale D row by beta
    xorl %eax, %eax
    movq %rcx, %rdx            # save nl
    andq $-4, %rdx             # vector count
.Lp2_scale_vec:
    cmpq $0, %rdx
    je .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    subq $4, %rdx
    jmp .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq %rcx, %rax
    jge .Lp2_scale_done
    vmovsd (%r14,%rax,8), %xmm4
    vmulpd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lp2_scale_scalar
.Lp2_scale_done:

    # j loop
    xorl %ebp, %ebp
.Lp2_j:
    cmpq %rsi, %rbp            # j >= nj?
    jge .Lp2_j_done

    # load tmp[i][j] broadcast
    movq (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r15 = C + j * nl * 8
    movq %rbp, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r15

    # l vector part
    xorl %eax, %eax
    movq %rcx, %rdx
    andq $-4, %rdx
.Lp2_l_vec:
    cmpq $0, %rdx
    je .Lp2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    subq $4, %rdx
    jmp .Lp2_l_vec
.Lp2_l_scalar:
    cmpq %rcx, %rax
    jge .Lp2_l_done
    movq (%r15,%rax,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    movq (%r14,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .Lp2_l_scalar
.Lp2_l_done:

    incq %rbp
    jmp .Lp2_j
.Lp2_j_done:

    incq %rbx
    jmp .Lp2_i
.Lp2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
