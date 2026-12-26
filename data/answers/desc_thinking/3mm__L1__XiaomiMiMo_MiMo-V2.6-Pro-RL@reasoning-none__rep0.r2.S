# mm3
#   E = A * B : (ni x nk) * (nk x nj) -> ni x nj
#   F = C * D : (nj x nm) * (nm x nl) -> nj x nl
#   G = E * F : (ni x nj) * (nj x nl) -> ni x nl
# Row-major, doubles.  G is the output.
# SysV: rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack: A B F C D G at 8/16/24/32/40/48(%rsp)

.globl mm3
.text
.align 16

mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # args now at 48/56/64/72/80/88(%rbp) : A B F C D G
    mov    48(%rbp), %r12   # A
    mov    56(%rbp), %r13   # B
    mov    64(%rbp), %r11   # F  (scratch)
    mov    72(%rbp), %r14   # C
    mov    80(%rbp), %r15   # D
    mov    88(%rbp), %rbx   # G  (output)

    # Save 6 scalar values: ni,nj,nk,nl,nm,E
    push   %rdi             # ni
    push   %rsi             # nj
    push   %rdx             # nk
    push   %rcx             # nl
    push   %r8              # nm
    push   %r9              # E
    # now: ni@-48  nj@-56  nk@-64  nl@-72  nm@-80  E@-88

    # ---- clear E (ni x nj) ----
    mov    -48(%rbp), %rax
    imul   -56(%rbp), %rax
    mov    %r9, %rdi
    mov    %rax, %rcx
    xorpd  %xmm0, %xmm0
.LcE:
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jg     .LcE

    # ---- E = A * B ----
    xor    %rcx, %rcx
.E_k:
    cmp    -64(%rbp), %rcx
    jge    .E_kd
    mov    %rcx, %r8
    imul   -56(%rbp), %r8
    lea    (%r13,%r8,8), %r8      # B + k*nj
    xor    %rdi, %rdi
.E_i:
    cmp    -48(%rbp), %rdi
    jge    .E_id
    mov    %rdi, %rax
    imul   -64(%rbp), %rax
    add    %rcx, %rax
    movsd  (%r12,%rax,8), %xmm0
    movddup %xmm0, %xmm0
    mov    %rdi, %rax
    imul   -56(%rbp), %rax
    lea    (%r9,%rax,8), %rsi     # E + i*nj
    mov    %r8, %r10              # B row
    mov    -56(%rbp), %r8         # nj
.E_j:
    cmp    $4, %r8
    jl     .E_jt
    movupd (%r10), %xmm1
    movupd 16(%r10), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    movupd (%rsi), %xmm3
    movupd 16(%rsi), %xmm4
    addpd  %xmm1, %xmm3
    addpd  %xmm2, %xmm4
    movupd %xmm3, (%rsi)
    movupd %xmm4, 16(%rsi)
    add    $32, %r10
    add    $32, %rsi
    sub    $4, %r8
    jmp    .E_j
.E_jt:
    test   %r8, %r8
    jz     .E_jd
    movsd  (%r10), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%rsi), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%rsi)
    add    $8, %r10
    add    $8, %rsi
    dec    %r8
    jmp    .E_jt
.E_jd:
    inc    %rdi
    jmp    .E_i
.E_id:
    inc    %rcx
    jmp    .E_k
.E_kd:

    # ---- clear F (nj x nl) ----
    mov    -56(%rbp), %rax
    imul   -72(%rbp), %rax
    mov    %r11, %rdi
    mov    %rax, %rcx
    xorpd  %xmm0, %xmm0
.LcF:
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jg     .LcF

    # ---- F = C * D ----
    xor    %rcx, %rcx
.F_k:
    cmp    -80(%rbp), %rcx
    jge    .F_kd
    mov    %rcx, %r8
    imul   -72(%rbp), %r8
    lea    (%r15,%r8,8), %r8      # D + k*nl
    xor    %rdi, %rdi
.F_i:
    cmp    -56(%rbp), %rdi
    jge    .F_id
    mov    %rdi, %rax
    imul   -80(%rbp), %rax
    add    %rcx, %rax
    movsd  (%r14,%rax,8), %xmm0
    movddup %xmm0, %xmm0
    mov    %rdi, %rax
    imul   -72(%rbp), %rax
    lea    (%r11,%rax,8), %rsi    # F + i*nl
    mov    %r8, %r10              # D row
    mov    -72(%rbp), %r8         # nl
.F_j:
    cmp    $4, %r8
    jl     .F_jt
    movupd (%r10), %xmm1
    movupd 16(%r10), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    movupd (%rsi), %xmm3
    movupd 16(%rsi), %xmm4
    addpd  %xmm1, %xmm3
    addpd  %xmm2, %xmm4
    movupd %xmm3, (%rsi)
    movupd %xmm4, 16(%rsi)
    add    $32, %r10
    add    $32, %rsi
    sub    $4, %r8
    jmp    .F_j
.F_jt:
    test   %r8, %r8
    jz     .F_jd
    movsd  (%r10), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%rsi), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%rsi)
    add    $8, %r10
    add    $8, %rsi
    dec    %r8
    jmp    .F_jt
.F_jd:
    inc    %rdi
    jmp    .F_i
.F_id:
    inc    %rcx
    jmp    .F_k
.F_kd:

    # ---- clear G (ni x nl) ----
    mov    -48(%rbp), %rax
    imul   -72(%rbp), %rax
    mov    %rbx, %rdi
    mov    %rax, %rcx
    xorpd  %xmm0, %xmm0
.LcG:
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jg     .LcG

    # ---- G = E * F ----
    xor    %rcx, %rcx
.G_k:
    cmp    -56(%rbp), %rcx
    jge    .G_kd
    mov    %rcx, %r8
    imul   -72(%rbp), %r8
    lea    (%r11,%r8,8), %r8      # F + k*nl
    xor    %rdi, %rdi
.G_i:
    cmp    -48(%rbp), %rdi
    jge    .G_id
    mov    %rdi, %rax
    imul   -56(%rbp), %rax
    add    %rcx, %rax
    mov    -88(%rbp), %rsi
    movsd  (%rsi,%rax,8), %xmm0
    movddup %xmm0, %xmm0
    mov    %rdi, %rax
    imul   -72(%rbp), %rax
    lea    (%rbx,%rax,8), %rsi    # G + i*nl
    mov    %r8, %r10              # F row
    mov    -72(%rbp), %r8         # nl
.G_j:
    cmp    $4, %r8
    jl     .G_jt
    movupd (%r10), %xmm1
    movupd 16(%r10), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    movupd (%rsi), %xmm3
    movupd 16(%rsi), %xmm4
    addpd  %xmm1, %xmm3
    addpd  %xmm2, %xmm4
    movupd %xmm3, (%rsi)
    movupd %xmm4, 16(%rsi)
    add    $32, %r10
    add    $32, %rsi
    sub    $4, %r8
    jmp    .G_j
.G_jt:
    test   %r8, %r8
    jz     .G_jd
    movsd  (%r10), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%rsi), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%rsi)
    add    $8, %r10
    add    $8, %rsi
    dec    %r8
    jmp    .G_jt
.G_jd:
    inc    %rdi
    jmp    .G_i
.G_id:
    inc    %rcx
    jmp    .G_k
.G_kd:

    add    $48, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
