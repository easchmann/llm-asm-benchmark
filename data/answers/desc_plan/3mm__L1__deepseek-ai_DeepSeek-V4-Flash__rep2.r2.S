.globl mm3
.text
mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save sizes in callee-saved regs (won't be used during loops)
    movq %rdi, %rbx   # ni
    movq %rsi, %r12   # nj
    movq %rdx, %r13   # nk
    movq %rcx, %r14   # nl
    movq %r8,  %r15   # nm

    # Load pointers from stack
    movq 56(%rsp), %rsi   # A
    movq 64(%rsp), %rdx   # B
    movq 72(%rsp), %r8    # F
    movq 80(%rsp), %r9    # C
    movq 88(%rsp), %r10   # D
    movq 96(%rsp), %r11   # G
    # E is in rdi

    # We'll need E for later, save it in rax
    movq %rdi, %rax

    # ------------------------------------------------------------
    # E = A*B
    # Use: rdi=i, rcx=j, rsi=A, rdx=B, rax=E, r13=nk, r12=nj, rbx=ni
    movq $0, %rdi
.L_Ei:
    cmpq %rbx, %rdi
    jge .L_Edone
    movq $0, %rcx
.L_Ej:
    cmpq %r12, %rcx
    jge .L_Enext
    xorpd %xmm0, %xmm0
    movq $0, %r8   # k
.L_Ek:
    cmpq %r13, %r8
    jge .L_Estore
    # A[i][k]
    movq %rdi, %r14
    imulq %r13, %r14
    addq %r8, %r14
    shlq $3, %r14
    movsd (%rsi,%r14), %xmm1
    # B[k][j]
    movq %r8, %r14
    imulq %r12, %r14
    addq %rcx, %r14
    shlq $3, %r14
    movsd (%rdx,%r14), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r8
    jmp .L_Ek
.L_Estore:
    # E[i][j]
    movq %rdi, %r14
    imulq %r12, %r14
    addq %rcx, %r14
    shlq $3, %r14
    movsd %xmm0, (%rax,%r14)
    incq %rcx
    jmp .L_Ej
.L_Enext:
    incq %rdi
    jmp .L_Ei
.L_Edone:

    # ------------------------------------------------------------
    # F = C*D
    # C=r9, D=r10, F=r8, nj=r12, nl=r14, nm=r15
    # Use: rdi=i, rcx=j, rsi=k
    movq $0, %rdi
.L_Fi:
    cmpq %r12, %rdi
    jge .L_Fdone
    movq $0, %rcx
.L_Fj:
    cmpq %r14, %rcx
    jge .L_Fnext
    xorpd %xmm0, %xmm0
    movq $0, %rsi
.L_Fk:
    cmpq %r15, %rsi
    jge .L_Fstore
    # C[i][k] at (i*nm + k)*8
    movq %rdi, %r13
    imulq %r15, %r13
    addq %rsi, %r13
    shlq $3, %r13
    movsd (%r9,%r13), %xmm1
    # D[k][j] at (k*nl + j)*8
    movq %rsi, %r13
    imulq %r14, %r13
    addq %rcx, %r13
    shlq $3, %r13
    movsd (%r10,%r13), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rsi
    jmp .L_Fk
.L_Fstore:
    # F[i][j]
    movq %rdi, %r13
    imulq %r14, %r13
    addq %rcx, %r13
    shlq $3, %r13
    movsd %xmm0, (%r8,%r13)
    incq %rcx
    jmp .L_Fj
.L_Fnext:
    incq %rdi
    jmp .L_Fi
.L_Fdone:

    # ------------------------------------------------------------
    # G = E*F
    # E=rax, F=r8, G=r11, ni=rbx, nj=r12, nl=r14
    movq $0, %rdi
.L_Gi:
    cmpq %rbx, %rdi
    jge .L_Gdone
    movq $0, %rcx
.L_Gj:
    cmpq %r14, %rcx
    jge .L_Gnext
    xorpd %xmm0, %xmm0
    movq $0, %rsi
.L_Gk:
    cmpq %r12, %rsi
    jge .L_Gstore
    # E[i][k] at (i*nj + k)*8
    movq %rdi, %r13
    imulq %r12, %r13
    addq %rsi, %r13
    shlq $3, %r13
    movsd (%rax,%r13), %xmm1
    # F[k][j] at (k*nl + j)*8
    movq %rsi, %r13
    imulq %r14, %r13
    addq %rcx, %r13
    shlq $3, %r13
    movsd (%r8,%r13), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rsi
    jmp .L_Gk
.L_Gstore:
    # G[i][j]
    movq %rdi, %r13
    imulq %r14, %r13
    addq %rcx, %r13
    shlq $3, %r13
    movsd %xmm0, (%r11,%r13)
    incq %rcx
    jmp .L_Gj
.L_Gnext:
    incq %rdi
    jmp .L_Gi
.L_Gdone:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
