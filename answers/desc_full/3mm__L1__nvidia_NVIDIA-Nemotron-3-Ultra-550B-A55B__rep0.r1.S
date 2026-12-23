.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and the incoming E pointer (in %r9)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r9          # save original E pointer at top of stack

    # After 6 pushes, stack layout (from %rsp upwards):
    #   0(%rsp)       : saved %r9 (E)
    #   8(%rsp)       : saved %r15
    #   16(%rsp)      : saved %r14
    #   24(%rsp)      : saved %r13
    #   32(%rsp)      : saved %r12
    #   40(%rsp)      : saved %rbx
    #   48(%rsp)      : return address
    #   56(%rsp)      : A
    #   64(%rsp)      : B
    #   72(%rsp)      : F
    #   80(%rsp)      : C
    #   88(%rsp)      : D
    #   96(%rsp)      : G

    # ============================================================
    # 1) E = A * B   (A: ni x nk, B: nk x nj, E: ni x nj)
    # ============================================================
    movq 56(%rsp), %r10        # %r10 = A
    movq 64(%rsp), %r11        # %r11 = B
    # %r9 = E (already in %r9)
    # %rdi = ni, %rsi = nj, %rdx = nk

    xorq %rbx, %rbx            # i = 0
.loop_i_E:
    cmpq %rdi, %rbx
    jge .done_i_E

    # A_row = A + i * nk * 8
    movq %rbx, %rax
    imulq %rdx, %rax
    salq $3, %rax
    leaq (%r10,%rax), %r13     # %r13 = A_row

    # E_row = E + i * nj * 8
    movq %rbx, %rax
    imulq %rsi, %rax
    salq $3, %rax
    leaq (%r9,%rax), %r14      # %r14 = E_row

    xorq %r12, %r12            # jj = 0
.loop_jj_E:
    cmpq %rsi, %r12
    jge .done_jj_E

    leaq 4(%r12), %rax
    cmpq %rsi, %rax
    jg .jj_scalar_E            # remainder handling

    # Vectorized block (4 columns)
    # B_base = B + jj * 8
    movq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r15     # %r15 = B_base

    vxorpd %ymm0, %ymm0, %ymm0 # clear accumulator

    xorq %r8, %r8              # k = 0
.loop_k_E:
    cmpq %rdx, %r8
    jge .done_k_E

    # load a = A_row[k]  (FIXED: removed +8 offset)
    movsd (%r13,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm2  # broadcast a to ymm2

    # load b = B_base + k * nj * 8
    movq %r8, %rax
    imulq %rsi, %rax
    salq $3, %rax
    vmovupd (%r15,%rax), %ymm1

    # ymm0 += ymm2 * ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %r8
    jmp .loop_k_E

.done_k_E:
    vmovupd %ymm0, (%r14,%r12,8)   # store 4 doubles to E_row + jj*8

    addq $4, %r12
    jmp .loop_jj_E

.jj_scalar_E:
    # Scalar cleanup for last 1-3 columns
    movq %r12, %r15            # %r15 = current jj
.loop_jj_scalar_E:
    cmpq %rsi, %r15
    jge .done_jj_scalar_E

    vxorpd %xmm0, %xmm0, %xmm0 # scalar sum
    xorq %r8, %r8              # k = 0
.loop_k_scalar_E:
    cmpq %rdx, %r8
    jge .done_k_scalar_E

    movsd (%r13,%r8,8), %xmm1          # a = A_row[k] (FIXED)
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    movsd (%r11,%rax,8), %xmm2         # b = B[k*nj + jj] (FIXED)
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .loop_k_scalar_E

.done_k_scalar_E:
    movsd %xmm0, (%r14,%r15,8)         # store to E_row[jj]
    incq %r15
    jmp .loop_jj_scalar_E

.done_jj_scalar_E:
    jmp .next_i_E

.done_jj_E:
.next_i_E:
    incq %rbx
    jmp .loop_i_E

.done_i_E:

    # ============================================================
    # 2) F = C * D   (C: nj x nm, D: nm x nl, F: nj x nl)
    # ============================================================
    movq 80(%rsp), %r10        # %r10 = C
    movq 88(%rsp), %r11        # %r11 = D
    movq 72(%rsp), %r9         # %r9  = F (output)
    movq %r8, %rdx             # %rdx = nm (inner dimension)
    # %rcx = nl (stride and column limit)
    # %rsi = nj (row limit)

    xorq %rbx, %rbx            # i = 0
.loop_i_F:
    cmpq %rsi, %rbx
    jge .done_i_F

    # C_row = C + i * nm * 8
    movq %rbx, %rax
    imulq %rdx, %rax
    salq $3, %rax
    leaq (%r10,%rax), %r13     # %r13 = C_row

    # F_row = F + i * nl * 8
    movq %rbx, %rax
    imulq %rcx, %rax
    salq $3, %rax
    leaq (%r9,%rax), %r14      # %r14 = F_row

    xorq %r12, %r12            # jj = 0
.loop_jj_F:
    cmpq %rcx, %r12
    jge .done_jj_F

    leaq 4(%r12), %rax
    cmpq %rcx, %rax
    jg .jj_scalar_F

    # D_base = D + jj * 8
    movq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r15     # %r15 = D_base

    vxorpd %ymm0, %ymm0, %ymm0

    xorq %r8, %r8              # k = 0
.loop_k_F:
    cmpq %rdx, %r8
    jge .done_k_F

    movsd (%r13,%r8,8), %xmm1  # FIXED: removed +8 offset
    vbroadcastsd %xmm1, %ymm2

    movq %r8, %rax
    imulq %rcx, %rax
    salq $3, %rax
    vmovupd (%r15,%rax), %ymm1

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %r8
    jmp .loop_k_F

.done_k_F:
    vmovupd %ymm0, (%r14,%r12,8)

    addq $4, %r12
    jmp .loop_jj_F

.jj_scalar_F:
    movq %r12, %r15
.loop_jj_scalar_F:
    cmpq %rcx, %r15
    jge .done_jj_scalar_F

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r8, %r8
.loop_k_scalar_F:
    cmpq %rdx, %r8
    jge .done_k_scalar_F

    movsd (%r13,%r8,8), %xmm1          # FIXED
    movq %r8, %rax
    imulq %rcx, %rax
    addq %r15, %rax
    movsd (%r11,%rax,8), %xmm2         # FIXED
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .loop_k_scalar_F

.done_k_scalar_F:
    movsd %xmm0, (%r14,%r15,8)
    incq %r15
    jmp .loop_jj_scalar_F

.done_jj_scalar_F:
    jmp .next_i_F

.done_jj_F:
.next_i_F:
    incq %rbx
    jmp .loop_i_F

.done_i_F:

    # ============================================================
    # 3) G = E * F   (E: ni x nj, F: nj x nl, G: ni x nl)
    # ============================================================
    movq (%rsp), %r9           # reload saved E pointer
    movq %r9, %r10             # %r10 = E
    movq 72(%rsp), %r11        # %r11 = F
    movq 96(%rsp), %r9         # %r9  = G (output)
    # %rdi = ni, %rsi = nj, %rcx = nl

    xorq %rbx, %rbx            # i = 0
.loop_i_G:
    cmpq %rdi, %rbx
    jge .done_i_G

    # E_row = E + i * nj * 8
    movq %rbx, %rax
    imulq %rsi, %rax
    salq $3, %rax
    leaq (%r10,%rax), %r13     # %r13 = E_row

    # G_row = G + i * nl * 8
    movq %rbx, %rax
    imulq %rcx, %rax
    salq $3, %rax
    leaq (%r9,%rax), %r14      # %r14 = G_row

    xorq %r12, %r12            # jj = 0
.loop_jj_G:
    cmpq %rcx, %r12
    jge .done_jj_G

    leaq 4(%r12), %rax
    cmpq %rcx, %rax
    jg .jj_scalar_G

    # F_base = F + jj * 8
    movq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r15     # %r15 = F_base

    vxorpd %ymm0, %ymm0, %ymm0

    xorq %r8, %r8              # k = 0
.loop_k_G:
    cmpq %rsi, %r8
    jge .done_k_G

    movsd (%r13,%r8,8), %xmm1  # FIXED: removed +8 offset
    vbroadcastsd %xmm1, %ymm2

    movq %r8, %rax
    imulq %rcx, %rax
    salq $3, %rax
    vmovupd (%r15,%rax), %ymm1

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %r8
    jmp .loop_k_G

.done_k_G:
    vmovupd %ymm0, (%r14,%r12,8)

    addq $4, %r12
    jmp .loop_jj_G

.jj_scalar_G:
    movq %r12, %r15
.loop_jj_scalar_G:
    cmpq %rcx, %r15
    jge .done_jj_scalar_G

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r8, %r8
.loop_k_scalar_G:
    cmpq %rsi, %r8
    jge .done_k_scalar_G

    movsd (%r13,%r8,8), %xmm1          # FIXED
    movq %r8, %rax
    imulq %rcx, %rax
    addq %r15, %rax
    movsd (%r11,%rax,8), %xmm2         # FIXED
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .loop_k_scalar_G

.done_k_scalar_G:
    movsd %xmm0, (%r14,%r15,8)
    incq %r15
    jmp .loop_jj_scalar_G

.done_jj_scalar_G:
    jmp .next_i_G

.done_jj_G:
.next_i_G:
    incq %rbx
    jmp .loop_i_G

.done_i_G:

    # Epilogue: restore registers and return
    popq %r9
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size mm3, .-mm3
