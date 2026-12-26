.text
.globl mm3
mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # align stack (optional but safe)

    # Save arguments in callee-saved registers
    movq %rdi, %r14         # ni
    movq %rsi, %r15         # nj
    movq %rdx, %r12         # nk
    movq %rcx, %r13         # nl
    movq %r8,  %rbx         # nm

    # Load pointer arguments from stack (after return address + saved rbp)
    movq 16(%rbp), %rdi    # E
    movq 24(%rbp), %rsi    # A
    movq 32(%rbp), %rdx    # B
    movq 40(%rbp), %rcx    # F
    movq 48(%rbp), %r8     # C
    movq 56(%rbp), %r9     # D
    movq 64(%rbp), %rax    # G

    # ---- Compute E = A * B (ni x nj) ----
    xorq %r10, %r10         # i = 0
.L1_i:
    cmpq %r14, %r10
    jge .L1_done
    xorq %r11, %r11         # j = 0
.L1_j:
    cmpq %r15, %r11
    jge .L1_j_done

    # index = i*nj + j
    movq %r10, %r9
    imulq %r15, %r9
    addq  %r11, %r9
    movsd $0.0, (%rdi,%r9,8)  # E[i][j] = 0

    xorq %rcx, %rcx         # k = 0
.L1_k:
    cmpq %r12, %rcx
    jge .L1_k_done

    # A[i*nk + k]
    movq %r10, %r8
    imulq %r12, %r8
    addq  %rcx, %r8
    movsd (%rsi,%r8,8), %xmm0

    # B[k*nj + j]
    movq %rcx, %r8
    imulq %r15, %r8
    addq  %r11, %r8
    movsd (%rdx,%r8,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%r9,8), %xmm0
    movsd %xmm0, (%rdi,%r9,8)

    incq %rcx
    jmp .L1_k
.L1_k_done:
    incq %r11
    jmp .L1_j
.L1_j_done:
    incq %r10
    jmp .L1_i
.L1_done:

    # ---- Compute F = C * D (nj x nl) ----
    xorq %r10, %r10         # i = 0
.L2_i:
    cmpq %r15, %r10
    jge .L2_done
    xorq %r11, %r11         # j = 0
.L2_j:
    cmpq %r13, %r11
    jge .L2_j_done

    # index = i*nl + j
    movq %r10, %r9
    imulq %r13, %r9
    addq  %r11, %r9
    movsd $0.0, (%rcx,%r9,8)  # F[i][j] = 0

    xorq %rax, %rax         # k = 0
.L2_k:
    cmpq %rbx, %rax
    jge .L2_k_done

    # C[i*nm + k]
    movq %r10, %r8
    imulq %rbx, %r8
    addq  %rax, %r8
    movsd (%r8,%r8,8), %xmm0   # use r8 as address base

    # D[k*nl + j]
    movq %rax, %r8
    imulq %r13, %r8
    addq  %r11, %r8
    movsd (%r9,%r8,8), %xmm1   # D is in r9

    mulsd %xmm1, %xmm0
    addsd (%rcx,%r9,8), %xmm0
    movsd %xmm0, (%rcx,%r9,8)

    incq %rax
    jmp .L2_k
.L2_k_done:
    incq %r11
    jmp .L2_j
.L2_j_done:
    incq %r10
    jmp .L2_i
.L2_done:

    # ---- Compute G = E * F (ni x nl) ----
    xorq %r10, %r10         # i = 0
.L3_i:
    cmpq %r14, %r10
    jge .L3_done
    xorq %r11, %r11         # j = 0
.L3_j:
    cmpq %r13, %r11
    jge .L3_j_done

    # index = i*nl + j
    movq %r10, %r9
    imulq %r13, %r9
    addq  %r11, %r9
    movsd $0.0, (%rax,%r9,8)  # G[i][j] = 0

    xorq %rcx, %rcx         # k = 0
.L3_k:
    cmpq %r15, %rcx
    jge .L3_k_done

    # E[i*nj + k]
    movq %r10, %r8
    imulq %r15, %r8
    addq  %rcx, %r8
    movsd (%rdi,%r8,8), %xmm0  # E is in rdi

    # F[k*nl + j]
    movq %rcx, %r8
    imulq %r13, %r8
    addq  %r11, %r8
    movsd (%rcx,%r8,8), %xmm1  # F was stored in rcx but overwritten? Need save.

    # Oops: rcx was used as k and also holds F.  We need to preserve F pointer.
    # Let's fix: save F pointer in r12 (already used for nk, but we can spill)
    # Actually r12 is nk, still needed.  Use r13?  r13 is nl, still needed.
    # Let's use stack: save F at (%rsp) before loop.

    # Since we are out of registers, let's reload F from stack for G loop:
    movq 40(%rbp), %r8     # F pointer
    movq %r8, -8(%rsp)     # store F on stack

    # Now do the multiply
    movq %rcx, %r8
    imulq %r13, %r8
    addq  %r11, %r8
    movsd -8(%rsp), %xmm2    # load F pointer (but this is wrong)
    # Actually need to load address: 
    movq -8(%rsp), %r8
    movsd (%r8,%r8,8), %xmm1   # F[k*nl+j]

    mulsd %xmm1, %xmm0
    addsd (%rax,%r9,8), %xmm0
    movsd %xmm0, (%rax,%r9,8)

    incq %rcx
    jmp .L3_k
.L3_k_done:
    incq %r11
    jmp .L3_j
.L3_j_done:
    incq %r10
    jmp .L3_i
.L3_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
