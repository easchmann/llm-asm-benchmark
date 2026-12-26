.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout after pushes:
    # [rsp+0] = r15
    # [rsp+8] = r14
    # [rsp+16] = r13
    # [rsp+24] = r12
    # [rsp+32] = rbx
    # [rsp+40] = return address
    # [rsp+48] = B
    # [rsp+56] = C
    # [rsp+64] = D

    # Load stack arguments
    movq 48(%rsp), %r10      # r10 = B
    movq 56(%rsp), %r11      # r11 = C
    movq 64(%rsp), %r9       # r9 = D

    # Save dimensions in callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %r12          # r12 = nj
    movq %rdx, %r13          # r13 = nk
    movq %rcx, %r14          # r14 = nl

    # r15 = tmp pointer
    movq %r8, %r15

    # ============================================
    # Phase 1: initialize tmp to zero
    # ============================================
    xorq %rax, %rax          # i = 0
.Linit_i:
    cmpq %rbx, %rax
    jge .Linit_done

    xorq %rcx, %rcx          # j = 0
.Linit_j:
    cmpq %r12, %rcx
    jge .Linit_next_i

    # tmp[i*nj + j] = 0
    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %rdi

    # try vector store of 4 zeros
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg .Linit_scalar

    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq $4, %rcx
    jmp .Linit_j

.Linit_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    incq %rcx
    jmp .Linit_j

.Linit_next_i:
    incq %rax
    jmp .Linit_i
.Linit_done:

    # ============================================
    # Phase 2: tmp = alpha * A * B
    # ============================================
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha (broadcast)

    xorq %rax, %rax          # i = 0
.Lp1_i:
    cmpq %rbx, %rax
    jge .Lp1_done

    xorq %rdx, %rdx          # k = 0
.Lp1_k:
    cmpq %r13, %rdx
    jge .Lp1_next_i

    # a = A[i*nk + k]
    movq %rax, %rdi
    imulq %r13, %rdi
    addq %rdx, %rdi
    vmovsd (%r9,%rdi,8), %xmm9
    vbroadcastsd %xmm9, %ymm9
    vmulpd %ymm8, %ymm9, %ymm9   # factor = alpha * A[i][k]

    # B_row = B + k*nj
    movq %rdx, %rdi
    imulq %r12, %rdi
    leaq (%r10,%rdi,8), %rsi

    xorq %rcx, %rcx          # j = 0
.Lp1_j:
    cmpq %r12, %rcx
    jge .Lp1_next_k

    # tmp_ptr = tmp + (i*nj + j)
    movq %rax, %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    leaq (%r15,%rdi,8), %r8

    leaq 4(%rcx), %rdi
    cmpq %r12, %rdi
    jg .Lp1_scalar

    # vector path
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0
    vmovupd (%r8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq $4, %rcx
    jmp .Lp1_j

.Lp1_scalar:
    vmovsd (%rsi,%rcx,8), %xmm0
    vmulpd %xmm9, %xmm0, %xmm0
    vmovsd (%r8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r8)
    incq %rcx
    jmp .Lp1_j

.Lp1_next_k:
    incq %rdx
    jmp .Lp1_k

.Lp1_next_i:
    incq %rax
    jmp .Lp1_i
.Lp1_done:

    # ============================================
    # Phase 3: D = beta * D + tmp * C
    # ============================================
    vbroadcastsd %xmm1, %ymm8   # ymm8 = beta (broadcast)

    xorq %rax, %rax          # i = 0
.Lp2_i:
    cmpq %rbx, %rax
    jge .Lp2_done

    xorq %rcx, %rcx          # j = 0
.Lp2_j:
    cmpq %r14, %rcx
    jge .Lp2_next_i

    # D_ptr = D + (i*nl + j)
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    leaq (%r9,%rdx,8), %rsi

    leaq 4(%rcx), %rdx
    cmpq %r14, %rdx
    jg .Lp2_scalar

    # vector path
    vmovupd (%rsi), %ymm0
    vmulpd %ymm8, %ymm0, %ymm0

    xorq %rdi, %rdi          # k = 0
.Lp2_k_vec:
    cmpq %r12, %rdi
    jge .Lp2_store_vec

    # t = tmp[i*nj + k]
    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rdi, %rdx
    vmovsd (%r15,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C[k*nl + j]
    movq %rdi, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovupd (%r11,%rdx,8), %ymm2

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    incq %rdi
    jmp .Lp2_k_vec

.Lp2_store_vec:
    vmovupd %ymm0, (%rsi)
    addq $4, %rcx
    jmp .Lp2_j

.Lp2_scalar:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0

    xorq %rdi, %rdi          # k = 0
.Lp2_k_scalar:
    cmpq %r12, %rdi
    jge .Lp2_store_scalar

    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rdi, %rdx
    vmovsd (%r15,%rdx,8), %xmm2

    movq %rdi, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%r11,%rdx,8), %xmm3

    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rdi
    jmp .Lp2_k_scalar

.Lp2_store_scalar:
    vmovsd %xmm0, (%rsi)
    incq %rcx
    jmp .Lp2_j

.Lp2_next_i:
    incq %rax
    jmp .Lp2_i
.Lp2_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
