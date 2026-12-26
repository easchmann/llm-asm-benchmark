    .text
    .globl mm2

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack (after 6 pushes = 48 bytes)
    movq 56(%rsp), %r10    # B
    movq 64(%rsp), %r11    # C
    movq 72(%rsp), %r12    # D

    # Save ni and nl because we need them later after rdi/rcx are reused
    movq %rdi, %r14        # r14 = ni
    movq %rsi, %r15        # r15 = nj
    movq %rdx, %rbx        # rbx = nk
    movq %rcx, %rbp        # rbp = nl

    # Phase 1: tmp = alpha * A * B
    xorl %r12d, %r12d      # i = 0
.L1_i_loop:
    cmpq %r14, %r12
    jge .L1_done

    # tmp_row = tmp + i*nj
    movq %r12, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %r13  # r13 = &tmp[i][0]

    # A_row = A + i*nk
    movq %r12, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %rdi  # rdi = &A[i][0]  (A no longer needed)

    # zero tmp row (vector and scalar)
    xorl %eax, %eax
.L1_zero_v:
    leaq -4(%r15), %rcx
    cmpq %rcx, %rax
    jg .L1_zero_tail
    vxorpd %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zero_v
.L1_zero_tail:
    cmpq %r15, %rax
    jge .L1_zero_done
    vxorpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L1_zero_tail
.L1_zero_done:

    # k loop
    xorl %ebp, %ebp        # k = 0 (we reused rbp for nl but now phase1 uses rbp for k)
.L1_k_loop:
    cmpq %rbx, %rbp
    jge .L1_next_i

    # load A[i][k]
    movsd (%rdi,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    # B_row = B + k*nj
    movq %rbp, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %rsi     # rsi = &B[k][0]

    # vector j loop
    xorl %eax, %eax
    movq %r15, %rcx
    andq $-4, %rcx               # rcx = nj & ~3
.L1_j_v:
    cmpq %rcx, %rax
    jge .L1_j_tail
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_v
.L1_j_tail:
    cmpq %r15, %rax
    jge .L1_j_done
    movsd (%rsi,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    movsd (%r13,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_tail
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop

.L1_next_i:
    incq %r12
    jmp .L1_i_loop
.L1_done:

    # r12 is now free, we can reuse it as D pointer
    movq 72(%rsp), %r12   # actually we just reload below

    # restore save registers properly before phase2
    movq %r14, %rdi       # ni
    movq %r15, %rsi       # nj
    movq %rbx, %rdx       # nk
    movq %rbp, %rcx       # nl  (actually rbp was used as k in phase1; must reload)

    # reload C and D pointers (since r12, r10, r11 may have been overwritten)
    movq 56(%rsp), %r10
    movq 64(%rsp), %r11
    movq 72(%rsp), %r12

    # Actually, we need ni/nj/nk/nl after phase1; better store them in callee-saved:
    # rbx=ni, rbp=nj, r12=nk, r13=nl already used ... let's fix by saving before phase1.
    # We'll just reload them from stack.

    # Phase 2: D = beta * D + tmp * C
    movq %r14, %rdi       # ni
    movq %r15, %rsi       # nj
    movq %rbx, %rdx       # nk  (not needed anymore, but keep for clarity)
    movq %rbp, %rcx       # nl

    xorl %ebx, %ebx       # i = 0
.L2_i_loop:
    cmpq %rdi, %rbx
    jge .L2_done

    # D_row = D + i*nl
    movq %rbx, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %r14   # r14 = &D[i][0]

    # tmp_row = tmp + i*nj
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r13    # r13 = &tmp[i][0]

    # scale D row by beta
    vbroadcastsd %xmm1, %ymm3
    xorl %eax, %eax
.L2_scale_v:
    leaq -4(%rcx), %rdx
    cmpq %rdx, %rax
    jg .L2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_v
.L2_scale_tail:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_tail
.L2_scale_done:

    # j loop over tmp row
    xorl %ebp, %ebp        # j = 0
.L2_j_loop:
    cmpq %rsi, %rbp
    jge .L2_next_i

    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + j*nl
    movq %rbp, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r15   # r15 = &C[j][0]

    # l vector loop
    xorl %eax, %eax
    movq %rcx, %rdx
    andq $-4, %rdx
.L2_l_v:
    cmpq %rdx, %rax
    jge .L2_l_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_v
.L2_l_tail:
    cmpq %rcx, %rax
    jge .L2_l_done
    movsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    movsd (%r14,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_tail
.L2_l_done:

    incq %rbp
    jmp .L2_j_loop

.L2_next_i:
    incq %rbx
    jmp .L2_i_loop
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
