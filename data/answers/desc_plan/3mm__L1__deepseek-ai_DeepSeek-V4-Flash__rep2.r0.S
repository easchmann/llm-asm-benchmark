.globl mm3
.text
mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rbx   # ni
    movq %rsi, %r12   # nj
    movq %rdx, %r13   # nk
    movq %rcx, %r14   # nl
    movq %r8,  %r15   # nm

    movq 56(%rsp), %rsi   # A
    movq 64(%rsp), %rdx   # B
    movq 72(%rsp), %r8    # F
    movq 80(%rsp), %r9    # C
    movq 88(%rsp), %r10   # D
    movq 96(%rsp), %r11   # G
    # E is in rdi (original)

    # 1) E = A*B
    movq %rdi, %rax       # E pointer
    movq %rsi, %rcx       # A pointer
    movq %rdx, %rsi?      # We'll keep B in rdx.

    # Use r8 as i, r9 as j, r10 as k
    movq $0, %r8
.Ei:
    cmpq %rbx, %r8
    jge .Edone
    movq $0, %r9
.Ej:
    cmpq %r12, %r9
    jge .Enext
    xorpd %xmm0, %xmm0
    movq $0, %r10
.Ek:
    cmpq %r13, %r10
    jge .Estore
    # A[i][k] = (rcx + (i*nk + k)*8)
    movq %r8, %r11
    imulq %r13, %r11
    addq %r10, %r11
    shlq $3, %r11
    movsd (%rcx,%r11), %xmm1
    # B[k][j] = (rdx + (k*nj + j)*8)
    movq %r10, %r11
    imulq %r12, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd (%rdx,%r11), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .Ek
.Estore:
    # E[i][j] = (rax + (i*nj + j)*8)
    movq %r8, %r11
    imulq %r12, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd %xmm0, (%rax,%r11)
    incq %r9
    jmp .Ej
.Enext:
    incq %r8
    jmp .Ei
.Edone:

    # 2) F = C*D
    # C = r9, D = r10, F = r8, sizes: nj, nm, nl
    # We'll reuse rcx as C, rdx as D, rsi as F? We'll just reassign.
    movq %r9, %rcx      # C
    movq %r10, %rdx     # D
    movq %r8, %rsi      # F
    movq $0, %r8        # i
.Fi:
    cmpq %r12, %r8
    jge .Fdone
    movq $0, %r9        # j
.Fj:
    cmpq %r14, %r9
    jge .Fnext
    xorpd %xmm0, %xmm0
    movq $0, %r10       # k
.Fk:
    cmpq %r15, %r10
    jge .Fstore
    # C[i][k] = (rcx + (i*nm + k)*8)
    movq %r8, %r11
    imulq %r15, %r11
    addq %r10, %r11
    shlq $3, %r11
    movsd (%rcx,%r11), %xmm1
    # D[k][j] = (rdx + (k*nl + j)*8)
    movq %r10, %r11
    imulq %r14, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd (%rdx,%r11), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .Fk
.Fstore:
    # F[i][j] = (rsi + (i*nl + j)*8)
    movq %r8, %r11
    imulq %r14, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd %xmm0, (%rsi,%r11)
    incq %r9
    jmp .Fj
.Fnext:
    incq %r8
    jmp .Fi
.Fdone:

    # 3) G = E*F
    # E pointer still in rax, F pointer in rsi, G pointer in r11
    movq %rax, %rcx      # E
    movq %rsi, %rdx      # F
    movq %r11, %rsi      # G
    movq $0, %r8         # i
.Gi:
    cmpq %rbx, %r8
    jge .Gdone
    movq $0, %r9         # j
.Gj:
    cmpq %r14, %r9
    jge .Gnext
    xorpd %xmm0, %xmm0
    movq $0, %r10        # k
.Gk:
    cmpq %r12, %r10
    jge .Gstore
    # E[i][k] = (rcx + (i*nj + k)*8)
    movq %r8, %r11
    imulq %r12, %r11
    addq %r10, %r11
    shlq $3, %r11
    movsd (%rcx,%r11), %xmm1
    # F[k][j] = (rdx + (k*nl + j)*8)
    movq %r10, %r11
    imulq %r14, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd (%rdx,%r11), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .Gk
.Gstore:
    # G[i][j] = (rsi + (i*nl + j)*8)
    movq %r8, %r11
    imulq %r14, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd %xmm0, (%rsi,%r11)
    incq %r9
    jmp .Gj
.Gnext:
    incq %r8
    jmp .Gi
.Gdone:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
