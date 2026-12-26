### mm3.S ###
.text

.globl mm3
mm3:
    # Save callee-saved registers and allocate stack for arguments/local
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Load arguments (System V)
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E

    # Stack arguments (after return address + our pushes):
    # original stack: [ret]+8 -> A, +16 -> B, +24 -> F, +32 -> C, +40 -> D, +48 -> G
    movq 72(%rsp), %rax     # A
    movq %rax, 48(%rsp)
    movq 80(%rsp), %rax     # B
    movq %rax, 56(%rsp)
    movq 88(%rsp), %rax     # F
    movq %rax, 64(%rsp)     # note: this slot part of our allocation, not aligned to prior
    movq 96(%rsp), %rax     # C
    movq %rax, 72(%rsp)
    movq 104(%rsp), %rax    # D
    movq %rax, 80(%rsp)
    movq 112(%rsp), %rax    # G
    movq %rax, 88(%rsp)

    # ---------- Block 1: E = A * B (ni x nk * nk x nj) ----------
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 16(%rsp), %r12     # nk

    xorl %r14d, %r14d       # i = 0
.L1_i_loop:
    cmpq %rbx, %r14
    jge .L1_done

    # E_row = E + i*nj
    movq 40(%rsp), %r15     # E
    movq %r14, %rax
    imulq %rbp, %rax
    leaq (%r15,%rax,8), %r13   # E_row in r13

    # Zero out E_row: vector part (nj/4*4), scalar tail
    movq %rbp, %rcx
    andq $-4, %rcx           # vector_count * 4
    xorl %r8d, %r8d
.L1_zero_loop:
    cmpq %rcx, %r8
    jge .L1_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    addq $4, %r8
    jmp .L1_zero_loop
.L1_zero_done:
    # scalar zeros for tail
.L1_zero_tail:
    cmpq %rbp, %rcx
    jge .L1_zero_tail_done
    movq $0, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_zero_tail
.L1_zero_tail_done:

    # k-loop (0..nk-1)
    xorl %r15d, %r15d       # k = 0
.L1_k_loop:
    cmpq %r12, %r15
    jge .L1_k_done

    # a = A[i*nk + k]
    movq 48(%rsp), %rax     # A
    movq %r14, %rdx
    imulq %r12, %rdx
    addq %r15, %rdx
    movsd (%rax,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a,a,a,a}

    # B_ptr = B + k*nj
    movq 56(%rsp), %r10     # B
    movq %r15, %rax
    imulq %rbp, %rax
    leaq (%r10,%rax,8), %r11  # B_row in r11

    # vector part of j
    xorl %r8d, %r8d         # j_vec offset
    movq %rbp, %rcx
    andq $-4, %rcx
.L1_j_vec:
    cmpq %rcx, %r8
    jge .L1_j_vec_done
    vmovupd (%r11,%r8,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r8,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%r8,8)
    addq $4, %r8
    jmp .L1_j_vec
.L1_j_vec_done:

    # scalar tail j
.L1_j_scalar:
    cmpq %rbp, %rcx
    jge .L1_j_scalar_done
    movsd (%r11,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_j_scalar
.L1_j_scalar_done:

    incq %r15
    jmp .L1_k_loop
.L1_k_done:

    incq %r14
    jmp .L1_i_loop
.L1_done:

    # ---------- Block 2: F = C * D (nj x nm * nm x nl) ----------
    movq 8(%rsp), %rbx      # nj   (outer i)
    movq 24(%rsp), %rcx     # nl   (inner j)
    movq 32(%rsp), %r12     # nm   (k loop)

    xorl %r14d, %r14d       # i = 0
.L2_i_loop:
    cmpq %rbx, %r14
    jge .L2_done

    # F_row = F + i*nl
    movq 64(%rsp), %r15     # F
    movq %r14, %rax
    imulq %rcx, %rax
    leaq (%r15,%rax,8), %r13

    # Zero out F_row
    movq %rcx, %rdx
    andq $-4, %rdx
    xorl %r8d, %r8d
.L2_zero_loop:
    cmpq %rdx, %r8
    jge .L2_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    addq $4, %r8
    jmp .L2_zero_loop
.L2_zero_done:
.L2_zero_tail:
    cmpq %rcx, %rdx
    jge .L2_zero_tail_done
    movq $0, (%r13,%rdx,8)
    incq %rdx
    jmp .L2_zero_tail
.L2_zero_tail_done:

    # k-loop over nm
    xorl %r15d, %r15d
.L2_k_loop:
    cmpq %r12, %r15
    jge .L2_k_done

    # a = C[i*nm + k]
    movq 72(%rsp), %rax     # C
    movq %r14, %rdx
    imulq %r12, %rdx
    addq %r15, %rdx
    movsd (%rax,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_ptr = D + k*nl
    movq 80(%rsp), %r10     # D
    movq %r15, %rax
    imulq %rcx, %rax
    leaq (%r10,%rax,8), %r11

    # vector j
    xorl %r8d, %r8d
    movq %rcx, %rdx
    andq $-4, %rdx
.L2_j_vec:
    cmpq %rdx, %r8
    jge .L2_j_vec_done
    vmovupd (%r11,%r8,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r8,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%r8,8)
    addq $4, %r8
    jmp .L2_j_vec
.L2_j_vec_done:

.L2_j_scalar:
    cmpq %rcx, %rdx
    jge .L2_j_scalar_done
    movsd (%r11,%rdx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rdx,8), %xmm1
    movsd %xmm1, (%r13,%rdx,8)
    incq %rdx
    jmp .L2_j_scalar
.L2_j_scalar_done:

    incq %r15
    jmp .L2_k_loop
.L2_k_done:

    incq %r14
    jmp .L2_i_loop
.L2_done:

    # ---------- Block 3: G = E * F (ni x nj * nj x nl) ----------
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 24(%rsp), %r12     # nl

    xorl %r14d, %r14d
.L3_i_loop:
    cmpq %rbx, %r14
    jge .L3_done

    # G_row = G + i*nl
    movq 88(%rsp), %r15     # G
    movq %r14, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %r13

    # Zero out G_row
    movq %r12, %rcx
    andq $-4, %rcx
    xorl %r8d, %r8d
.L3_zero_loop:
    cmpq %rcx, %r8
    jge .L3_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    addq $4, %r8
    jmp .L3_zero_loop
.L3_zero_done:
.L3_zero_tail:
    cmpq %r12, %rcx
    jge .L3_zero_tail_done
    movq $0, (%r13,%rcx,8)
    incq %rcx
    jmp .L3_zero_tail
.L3_zero_tail_done:

    # k-loop over nj
    xorl %r15d, %r15d
.L3_k_loop:
    cmpq %rbp, %r15
    jge .L3_k_done

    # a = E[i*nj + k]
    movq 40(%rsp), %rax     # E
    movq %r14, %rdx
    imulq %rbp, %rdx
    addq %r15, %rdx
    movsd (%rax,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_ptr = F + k*nl
    movq 64(%rsp), %r10     # F
    movq %r15, %rax
    imulq %r12, %rax
    leaq (%r10,%rax,8), %r11

    xorl %r8d, %r8d
    movq %r12, %rcx
    andq $-4, %rcx
.L3_j_vec:
    cmpq %rcx, %r8
    jge .L3_j_vec_done
    vmovupd (%r11,%r8,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r8,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%r8,8)
    addq $4, %r8
    jmp .L3_j_vec
.L3_j_vec_done:

.L3_j_scalar:
    cmpq %r12, %rcx
    jge .L3_j_scalar_done
    movsd (%r11,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp .L3_j_scalar
.L3_j_scalar_done:

    incq %r15
    jmp .L3_k_loop
.L3_k_done:

    incq %r14
    jmp .L3_i_loop
.L3_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
