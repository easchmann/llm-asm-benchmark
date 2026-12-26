.text
.globl mm3
.type mm3,@function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# args (SysV): rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# stack: [rbp+16]=A [rbp+24]=B [rbp+32]=F [rbp+40]=C [rbp+48]=D [rbp+56]=G
#
# Plan:
#  E (ni x nj) = A (ni x nk) * B (nk x nj)
#  F (nj x nl) = C (nj x nm) * D (nm x nl)
#  G (ni x nl) = E (ni x nj) * F (nj x nl)

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    # Stack after pushes (from rsp going up), but we access original args via rbp-relative offsets of pushes.
    # We'll instead just save needed values into named-ish registers/stack slots manually.

    # Retrieve stack-passed args (original incoming stack, at rbp+16.. before our pushes)
    mov 16(%rbp), %r10   # A
    mov 24(%rbp), %r11   # B
    mov 32(%rbp), %r12   # F
    mov 40(%rbp), %r13   # C
    mov 48(%rbp), %r14   # D
    mov 56(%rbp), %r15   # G

    # Save everything we need in fixed stack slots relative to rbp for clarity.
    # Layout (after the 11 pushes above): we won't rely on exact offsets further;
    # instead allocate our own scratch area.

    sub $96, %rsp
    # scratch slots:
    # 0: ni  8: nj  16: nk  24: nl  32: nm
    # 40: E  48: A  56: B  64: F  72: C
    # 80: D  88: G
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    mov %r9, 40(%rsp)
    mov %r10, 48(%rsp)
    mov %r11, 56(%rsp)
    mov %r12, 64(%rsp)
    mov %r13, 72(%rsp)
    mov %r14, 80(%rsp)
    mov %r15, 88(%rsp)

    # ---------- Stage 1: E = A * B  (ni x nk)*(nk x nj) -> ni x nj ----------
    mov 0(%rsp), %r9      # ni
    mov 16(%rsp), %r10    # nk
    mov 8(%rsp), %r11     # nj
    mov 48(%rsp), %rax    # A
    mov 56(%rsp), %rbx    # B
    mov 40(%rsp), %rcx    # E

    xor %r12, %r12        # i = 0
.stage1_i:
    cmp %r9, %r12
    jge .stage1_done

    xor %r13, %r13        # j = 0
.stage1_j:
    cmp %r11, %r13
    jge .stage1_i_next

    xorpd %xmm0, %xmm0    # acc = 0
    xor %r14, %r14        # k = 0
.stage1_k:
    cmp %r10, %r14
    jge .stage1_k_done

    # A[i*nk + k]
    mov %r12, %r15
    imul %r10, %r15
    add %r14, %r15
    movsd (%rax,%r15,8), %xmm1

    # B[k*nj + j]
    mov %r14, %r8
    imul %r11, %r8
    add %r13, %r8
    movsd (%rbx,%r8,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r14
    jmp .stage1_k
.stage1_k_done:
    # E[i*nj + j] = acc
    mov %r12, %r15
    imul %r11, %r15
    add %r13, %r15
    movsd %xmm0, (%rcx,%r15,8)

    inc %r13
    jmp .stage1_j
.stage1_i_next:
    inc %r12
    jmp .stage1_i
.stage1_done:

    # ---------- Stage 2: F = C * D  (nj x nm)*(nm x nl) -> nj x nl ----------
    mov 8(%rsp), %r9       # nj
    mov 32(%rsp), %r10     # nm
    mov 24(%rsp), %r11     # nl
    mov 72(%rsp), %rax     # C
    mov 80(%rsp), %rbx     # D
    mov 64(%rsp), %rcx     # F

    xor %r12, %r12         # i = 0 (row of C / F)
.stage2_i:
    cmp %r9, %r12
    jge .stage2_done

    xor %r13, %r13         # j = 0 (col of D / F)
.stage2_j:
    cmp %r11, %r13
    jge .stage2_i_next

    xorpd %xmm0, %xmm0
    xor %r14, %r14         # k = 0
.stage2_k:
    cmp %r10, %r14
    jge .stage2_k_done

    mov %r12, %r15
    imul %r10, %r15
    add %r14, %r15
    movsd (%rax,%r15,8), %xmm1   # C[i*nm+k]

    mov %r14, %r8
    imul %r11, %r8
    add %r13, %r8
    movsd (%rbx,%r8,8), %xmm2    # D[k*nl+j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r14
    jmp .stage2_k
.stage2_k_done:
    mov %r12, %r15
    imul %r11, %r15
    add %r13, %r15
    movsd %xmm0, (%rcx,%r15,8)

    inc %r13
    jmp .stage2_j
.stage2_i_next:
    inc %r12
    jmp .stage2_i
.stage2_done:

    # ---------- Stage 3: G = E * F  (ni x nj)*(nj x nl) -> ni x nl ----------
    mov 0(%rsp), %r9       # ni
    mov 8(%rsp), %r10      # nj
    mov 24(%rsp), %r11     # nl
    mov 40(%rsp), %rax     # E
    mov 64(%rsp), %rbx     # F
    mov 88(%rsp), %rcx     # G

    xor %r12, %r12         # i = 0
.stage3_i:
    cmp %r9, %r12
    jge .stage3_done

    xor %r13, %r13         # j = 0
.stage3_j:
    cmp %r11, %r13
    jge .stage3_i_next

    xorpd %xmm0, %xmm0
    xor %r14, %r14         # k = 0
.stage3_k:
    cmp %r10, %r14
    jge .stage3_k_done

    mov %r12, %r15
    imul %r10, %r15
    add %r14, %r15
    movsd (%rax,%r15,8), %xmm1   # E[i*nj+k]

    mov %r14, %r8
    imul %r11, %r8
    add %r13, %r8
    movsd (%rbx,%r8,8), %xmm2    # F[k*nl+j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r14
    jmp .stage3_k
.stage3_k_done:
    mov %r12, %r15
    imul %r11, %r15
    add %r13, %r15
    movsd %xmm0, (%rcx,%r15,8)

    inc %r13
    jmp .stage3_j
.stage3_i_next:
    inc %r12
    jmp .stage3_i
.stage3_done:

    add $96, %rsp
    pop %r9
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.size mm3, .-mm3
