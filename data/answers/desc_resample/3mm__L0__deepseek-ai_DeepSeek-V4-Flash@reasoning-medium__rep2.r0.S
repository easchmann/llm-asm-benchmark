.section .text
.globl mm3
mm3:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save E (6th arg) in local stack
    movq %r9, -48(%rbp)

    # Move dimension arguments to callee-saved registers
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8, %rbx     # nm

    # ------------------------------------------------------------------
    # E = A * B   (ni x nj), A: rbp+16, B: rbp+24, E: -48(%rbp)
    # ------------------------------------------------------------------
    movq 16(%rbp), %r8    # A
    movq 24(%rbp), %r9    # B
    movq -48(%rbp), %r10  # E

    xorq %rax, %rax       # i = 0
.L_outer1:
    cmpq %r12, %rax
    jge .L_end1

    # A_row = A + i*nk
    movq %rax, %r11
    imulq %r14, %r11
    leaq (%r8,%r11,8), %r11

    # E_row = E + i*nj
    movq %rax, %rsi
    imulq %r13, %rsi
    leaq (%r10,%rsi,8), %rsi

    xorq %rcx, %rcx       # j = 0
.L_inner_j1:
    cmpq %r13, %rcx
    jge .L_next_i1

    xorpd %xmm0, %xmm0    # sum = 0.0

    xorq %rdx, %rdx       # k = 0
.L_inner_k1:
    cmpq %r14, %rdx
    jge .L_store1

    movsd (%r11,%rdx,8), %xmm1     # A_row[k]
    movq %rdx, %rdi
    imulq %r13, %rdi               # k*nj
    leaq (%r9,%rdi,8), %rdi        # B + k*nj*8
    movsd (%rdi,%rcx,8), %xmm2     # B[k*nj+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_inner_k1

.L_store1:
    movsd %xmm0, (%rsi,%rcx,8)     # E[i*nj+j] = sum
    incq %rcx
    jmp .L_inner_j1

.L_next_i1:
    incq %rax
    jmp .L_outer1
.L_end1:

    # ------------------------------------------------------------------
    # F = C * D   (nj x nl), C: rbp+40, D: rbp+48, F: rbp+32
    # ------------------------------------------------------------------
    movq 40(%rbp), %r8    # C
    movq 48(%rbp), %r9    # D
    movq 32(%rbp), %r10   # F

    xorq %rax, %rax       # i = 0
.L_outer2:
    cmpq %r13, %rax       # i < nj
    jge .L_end2

    # C_row = C + i*nm
    movq %rax, %r11
    imulq %rbx, %r11
    leaq (%r8,%r11,8), %r11

    # F_row = F + i*nl
    movq %rax, %rsi
    imulq %r15, %rsi
    leaq (%r10,%rsi,8), %rsi

    xorq %rcx, %rcx       # j = 0
.L_inner_j2:
    cmpq %r15, %rcx
    jge .L_next_i2

    xorpd %xmm0, %xmm0    # sum = 0.0

    xorq %rdx, %rdx       # k = 0
.L_inner_k2:
    cmpq %rbx, %rdx
    jge .L_store2

    movsd (%r11,%rdx,8), %xmm1     # C_row[k]
    movq %rdx, %rdi
    imulq %r15, %rdi               # k*nl
    leaq (%r9,%rdi,8), %rdi        # D + k*nl*8
    movsd (%rdi,%rcx,8), %xmm2     # D[k*nl+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_inner_k2

.L_store2:
    movsd %xmm0, (%rsi,%rcx,8)     # F[i*nl+j] = sum
    incq %rcx
    jmp .L_inner_j2

.L_next_i2:
    incq %rax
    jmp .L_outer2
.L_end2:

    # ------------------------------------------------------------------
    # G = E * F   (ni x nl), E: -48(%rbp), F: rbp+32, G: rbp+56
    # ------------------------------------------------------------------
    movq -48(%rbp), %r8   # E
    movq 32(%rbp), %r9    # F
    movq 56(%rbp), %r10   # G

    xorq %rax, %rax       # i = 0
.L_outer3:
    cmpq %r12, %rax
    jge .L_end3

    # E_row = E + i*nj
    movq %rax, %r11
    imulq %r13, %r11
    leaq (%r8,%r11,8), %r11

    # G_row = G + i*nl
    movq %rax, %rsi
    imulq %r15, %rsi
    leaq (%r10,%rsi,8), %rsi

    xorq %rcx, %rcx       # j = 0
.L_inner_j3:
    cmpq %r15, %rcx
    jge .L_next_i3

    xorpd %xmm0, %xmm0    # sum = 0.0

    xorq %rdx, %rdx       # k = 0
.L_inner_k3:
    cmpq %r13, %rdx
    jge .L_store3

    movsd (%r11,%rdx,8), %xmm1     # E_row[k]
    movq %rdx, %rdi
    imulq %r15, %rdi               # k*nl
    leaq (%r9,%rdi,8), %rdi        # F + k*nl*8
    movsd (%rdi,%rcx,8), %xmm2     # F[k*nl+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_inner_k3

.L_store3:
    movsd %xmm0, (%rsi,%rcx,8)     # G[i*nl+j] = sum
    incq %rcx
    jmp .L_inner_j3

.L_next_i3:
    incq %rax
    jmp .L_outer3
.L_end3:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
