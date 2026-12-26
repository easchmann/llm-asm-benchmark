    .text
    .globl mm3
    .type mm3, @function

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $16, %rsp

    # At entry, per System V:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
    # Stack args (after push frame):
    #   %rsp+16  = A
    #   %rsp+24  = B
    #   %rsp+32  = F
    #   %rsp+40  = C
    #   %rsp+48  = D
    #   %rsp+56  = G

    # Save all arguments to stack-local slots for reliable access
    # We'll use -8(%rsp) through -104(%rsp) for locals

    mov %rdi, -8(%rsp)       # ni
    mov %rsi, -16(%rsp)      # nj
    mov %rdx, -24(%rsp)      # nk
    mov %rcx, -32(%rsp)      # nl
    mov %r8,  -40(%rsp)      # nm
    mov %r9,  -48(%rsp)      # E
    mov 16(%rsp), -56(%rsp)  # A
    mov 24(%rsp), -64(%rsp)  # B
    mov 32(%rsp), -72(%rsp)  # F
    mov 40(%rsp), -80(%rsp)  # C
    mov 48(%rsp), -88(%rsp)  # D
    mov 56(%rsp), -96(%rsp)  # G

    # Now load into registers for use in loops
    # We'll use:
    #   %r12 = ni
    #   %r13 = nj
    #   %r14 = nk
    #   %r15 = nl
    #   %rbx = nm
    #   %r10 = E
    #   %r11 = A
    #   %rax = B
    #   %rcx = F
    #   %r8  = C
    #   %r9  = D
    #   %rdi = G

    mov -8(%rsp),  %r12       # ni
    mov -16(%rsp), %r13       # nj
    mov -24(%rsp), %r14       # nk
    mov -32(%rsp), %r15       # nl
    mov -40(%rsp), %rbx       # nm
    mov -48(%rsp), %r10       # E
    mov -56(%rsp), %r11       # A
    mov -64(%rsp), %rax       # B
    mov -72(%rsp), %rcx       # F
    mov -80(%rsp), %r8        # C
    mov -88(%rsp), %r9        # D
    mov -96(%rsp), %rdi       # G

    # ====================
    # Phase 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ====================
    xor %rsi, %rsi            # i = 0
.p1_i:
    cmp %r12, %rsi
    jge .p1_done
    mov $0, %rdx              # j = 0
.p1_j:
    cmp %r13, %rdx
    jge .p1_jdone
    xorps %xmm1, %xmm1        # acc = 0.0
    mov $0, %r10              # k = 0 (temporarily clobbering r10 which was E; we reload later)
.p1_k:
    cmp %r14, %r10
    jge .p1_kdone
    # idx_a = i * nk + k
    mov %rsi, %rax
    imul %r14, %rax
    add %r10, %rax
    # Load A[idx_a]
    mov -56(%rsp), %rcx       # A
    movsd (%rcx, %rax, 8), %xmm2
    # idx_b = k * nj + j
    mov %r10, %rax
    imul %r13, %rax
    add %rdx, %rax
    # Load B[idx_b]
    mov -64(%rsp), %rcx       # B
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r10
    jmp .p1_k
.p1_kdone:
    # Store to E[i*nj + j]
    mov %rsi, %rax
    imul %r13, %rax
    add %rdx, %rax
    mov -48(%rsp), %rcx       # E
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rdx
    jmp .p1_j
.p1_jdone:
    inc %rsi
    jmp .p1_i
.p1_done:

    # ====================
    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ====================
    xor %rsi, %rsi            # i = 0 (0 to nj-1)
.p2_i:
    cmp %r13, %rsi
    jge .p2_done
    mov $0, %rdx              # j = 0 (0 to nl-1)
.p2_j:
    cmp %r15, %rdx
    jge .p2_jdone
    xorps %xmm1, %xmm1
    mov $0, %r10              # k = 0 (0 to nm-1)
.p2_k:
    cmp %rbx, %r10
    jge .p2_kdone
    # idx_c = i * nm + k
    mov %rsi, %rax
    imul %rbx, %rax
    add %r10, %rax
    # Load C[idx_c]
    mov -80(%rsp), %rcx       # C
    movsd (%rcx, %rax, 8), %xmm2
    # idx_d = k * nl + j
    mov %r10, %rax
    imul %r15, %rax
    add %rdx, %rax
    # Load D[idx_d]
    mov -88(%rsp), %rcx       # D
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r10
    jmp .p2_k
.p2_kdone:
    # Store to F[i*nl + j]
    mov %rsi, %rax
    imul %r15, %rax
    add %rdx, %rax
    mov -72(%rsp), %rcx       # F
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rdx
    jmp .p2_j
.p2_jdone:
    inc %rsi
    jmp .p2_i
.p2_done:

    # ====================
    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ====================
    xor %rsi, %rsi            # i = 0 (0 to ni-1)
.p3_i:
    cmp %r12, %rsi
    jge .p3_done
    mov $0, %rdx              # j = 0 (0 to nl-1)
.p3_j:
    cmp %r15, %rdx
    jge .p3_jdone
    xorps %xmm1, %xmm1
    mov $0, %r10              # k = 0 (0 to nj-1)
.p3_k:
    cmp %r13, %r10
    jge .p3_kdone
    # idx_e = i * nj + k
    mov %rsi, %rax
    imul %r13, %rax
    add %r10, %rax
    # Load E[idx_e]
    mov -48(%rsp), %rcx       # E
    movsd (%rcx, %rax, 8), %xmm2
    # idx_f = k * nl + j
    mov %r10, %rax
    imul %r15, %rax
    add %rdx, %rax
    # Load F[idx_f]
    mov -72(%rsp), %rcx       # F
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r10
    jmp .p3_k
.p3_kdone:
    # Store to G[i*nl + j]
    mov %rsi, %rax
    imul %r15, %rax
    add %rdx, %rax
    mov -96(%rsp), %rcx       # G
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rdx
    jmp .p3_j
.p3_jdone:
    inc %rsi
    jmp .p3_i
.p3_done:

    # Epilogue
    add $16, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
