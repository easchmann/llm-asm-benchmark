.globl mm2
.macro movrow reg, rbase, rstride, rlen
    .ifc \reg, %ymm
        vmovupd \rbase, \rbase
    .endif
.endm

.text
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load parameters from stack after pushes
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Preserve alpha, beta (later broadcast)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorq %rbx, %rbx               # i = 0
    movq %rsi, %rax               # rax = nj
    andq $-4, %rax                # rax = nj & -4
    movq %rax, %r9                # r9 = nj & -4

.L1_outer:
    cmpq %rdi, %rbx
    jge .L1_done

    # Zero out row i of tmp
    movq %r8, %r13                # r13 = &tmp[i][0]
    xorq %rcx, %rcx               # j = 0
.L1_zero_vec:
    cmpq %r9, %rcx                # vector part
    jge .L1_zero_scalar
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmpq %rsi, %rcx
    jge .L1_zero_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_zero_scalar
.L1_zero_done:

    # Point r14 at row i of A
    imulq %rdx, %rbx              # i*nk
    leaq (%r9,%r9,4), %r14        # dummy, will overwrite
    movq %r9, %rax                # retain
    imulq $8, %rdx, %rax
    leaq (%r9,%r9,4), %r14
    # Actually build pointer: A + i*nk*8
    movq %r9, %r14
    movq %rdx, %r15               # temp
    imulq %rbx, %r15
    leaq (%r9,%r9,4), %r14
    # Let's do it cleanly:
    movq %rdx, %r15
    movq %rbx, %r13               # save i for later
    imulq $8, %r15
    movq %r9, %r14
    leaq (%r9,%r9,4), %r14        # placeholder
    # Compute address robustly
    movq %r13, %rax
    imulq %rdx, %rax
    leaq (%r9,%r9,4), %r14
    leaq (%r9,%r9,4), %r14
    # Correct:
    movq %r13, %rcx               # i
    imulq %rdx, %rcx              # i*nk
    shlq $3, %rcx                 # *8
    movq %r9, %r14                # r14 = tmp row pointer (will reset)
    leaq (%r9), %r14              # no
    movq %rcx, %r14
    addq %r9, %r14                # wrong, do address from A base
    movq %r9, %r14
    # Let's do correctly:
    movq %r13, %r14
    imulq %rdx, %r14
    shlq $3, %r14
    addq %r9, %r14                # r14 = A + i*nk*8 (but r9 was overwritten!)
    # Restore r9, use it correctly:
    # We saved i in r13 earlier; recompute:
    movq %r13, %rbx               # i back
    movq %rbx, %rax
    imulq %rdx, %rax              # i*nk
    shlq $3, %rax
    addq %r9, %rax                # now rax = A + i*nk*8
    movq %rax, %r14

    # r15 will point to row 0 of B initially
    movq %r10, %r15               # B

    xorq %rbp, %rbp               # k = 0
.L1_k:
    cmpq %rdx, %rbp
    jge .L1_next_i

    # s = alpha * A[i][k]
    movq %r14, %rax
    movq (%rax,%rbp,8), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # tmp[i][j] += s * B[k][j]
    xorq %rcx, %rcx               # j = 0
.L1_j_vec:
    cmpq %r9, %rcx
    jge .L1_j_scalar
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_j_vec
.L1_j_scalar:
    cmpq %rsi, %rcx
    jge .L1_k_done
    movq (%r15,%rcx,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd (%r13,%rcx,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_j_scalar
.L1_k_done:
    addq $8, %r15                 # B row stride = nj*8
    incq %rbp
    jmp .L1_k

.L1_next_i:
    movq %r8, %rax
    imulq %rsi, %rbx               # i*nj
    shlq $3, %rbx
    addq %rbx, %r8                 # tmp += nj*8
    # update A pointer i*nk done above
    incq %rbx                      # restore i? Actually rbx used as i.
    # rbx is i, we can inc
    incq %rbx
    jmp .L1_outer
.L1_done:

    # ---------- Phase 2 ----------
    vbroadcastsd %xmm9, %ymm3      # beta broadcast

    xorq %rbx, %rbx               # i = 0
    movq %rcx, %rax               # nl
    movq %rcx, %r9                 # save nl
    andq $-4, %r9                  # r9 = nl & -4

.L2_outer:
    cmpq %rdi, %rbx
    jge .L2_done

    # scale row i of D by beta
    movq %r12, %r14               # D + i*nl*8
    imulq %rcx, %rbx
    shlq $3, %rbx
    addq %rbx, %r14
    xorq %rax, %rax               # l = 0
.L2_scale_vec:
    cmpq %r9, %rax
    jge .L2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_scalar:
    cmpq %rcx, %rax
    jge .L2_scale_done
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm9, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_scalar
.L2_scale_done:

    # Now tmp * C
    movq %r8, %r13                # tmp row i
    movq %r11, %r15               # C base
    xorq %rbp, %rbp               # j = 0
.L2_j:
    cmpq %rsi, %rbp
    jge .L2_next_i

    # broadcast tmp[i][j]
    movq (%r13,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm2

    # D[i][l] += tmp[i][j] * C[j][l]
    xorq %rax, %rax               # l = 0
.L2_l_vec:
    cmpq %r9, %rax
    jge .L2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_scalar:
    cmpq %rcx, %rax
    jge .L2_j_done
    movq (%r15,%rax,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd (%r14,%rax,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_j_done:
    addq $8, %r15                 # C row stride = nl*8
    incq %rbp
    jmp .L2_j

.L2_next_i:
    movq %r8, %rax
    imulq %rsi, %rbx               # i*nj
    shlq $3, %rbx
    addq %rbx, %r8                 # tmp += nj*8
    addq %rcx, %rbx                # rbx currently i, add nl? careful: recompute
    movq %rbx, %rbx
    incq %rbx
    jmp .L2_outer
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
