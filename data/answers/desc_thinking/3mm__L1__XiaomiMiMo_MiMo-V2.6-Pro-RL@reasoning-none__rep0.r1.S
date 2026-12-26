# mm3
#   E = A*B : (ni x nk) * (nk x nj) -> ni x nj
#   F = C*D : (nj x nm) * (nm x nl) -> nj x nl
#   G = E*F : (ni x nj) * (nj x nl) -> ni x nl
# Row-major, doubles.  G is the output.
# SysV: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#  stack: A B F C D G at 8/16/24/32/40/48(%rsp) at entry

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
    mov    64(%rbp), %r10   # F
    mov    72(%rbp), %r14   # C
    mov    80(%rbp), %r15   # D
    mov    88(%rbp), %r11   # G

    # Save 6 values: sizes ni,nj,nk,nl,nm and E
    push   %rdi             # ni  [rbp-48]
    push   %rsi             # nj  [rbp-56]
    push   %rdx             # nk  [rbp-64]
    push   %rcx             # nl  [rbp-72]
    push   %r8              # nm  [rbp-80]
    push   %r9              # E   [rbp-88]

    # ---- clear E ----
    mov    -48(%rbp), %rax
    imul   -56(%rbp), %rax
    mov    -88(%rbp), %rdi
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
    lea    (%r13,%r8,8), %r8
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
    mov    -88(%rbp), %rsi
    lea    (%rsi,%rax,8), %rsi
    mov    %r8, %rbx
    mov    %rsi, %r9
    mov    -56(%rbp), %rsi
.E_j:
    cmp    $4, %rsi
    jl     .E_jt
    movupd (%rbx), %xmm1
    movupd 16(%rbx), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    movupd (%r9), %xmm3
    movupd 16(%r9), %xmm4
    addpd  %xmm1, %xmm3
    addpd  %xmm2, %xmm4
    movupd %xmm3, (%r9)
    movupd %xmm4, 16(%r9)
    add    $32, %rbx
    add    $32, %r9
    sub    $4, %rsi
    jmp    .E_j
.E_jt:
    test   %rsi, %rsi
    jz     .E_jd
    movsd  (%rbx), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%r9), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%r9)
    add    $8, %rbx
    add    $8, %r9
    dec    %rsi
    jmp    .E_jt
.E_jd:
    inc    %rdi
    jmp    .E_i
.E_id:
    inc    %rcx
    jmp    .E_k
.E_kd:

    # ---- clear F ----
    mov    -56(%rbp), %rax
    imul   -72(%rbp), %rax
    mov    64(%rbp), %rdi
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
    lea    (%r15,%r8,8), %r8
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
    mov    64(%rbp), %rsi
    lea    (%rsi,%rax,8), %rsi
    mov    %r8, %rbx
    mov    %rsi, %r9
    mov    -72(%rbp), %rsi
.F_j:
    cmp    $4, %rsi
    jl     .F_jt
    movupd (%rbx), %xmm1
    movupd 16(%rbx), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    movupd (%r9), %xmm3
    movupd 16(%r9), %xmm4
    addpd  %xmm1, %xmm3
    addpd  %xmm2, %xmm4
    movupd %xmm3, (%r9)
    movupd %xmm4, 16(%r9)
    add    $32, %rbx
    add    $32, %r9
    sub    $4, %rsi
    jmp    .F_j
.F_jt:
    test   %rsi, %rsi
    jz     .F_jd
    movsd  (%rbx), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%r9), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%r9)
    add    $8, %rbx
    add    $8, %r9
    dec    %rsi
    jmp    .F_jt
.F_jd:
    inc    %rdi
    jmp    .F_i
.F_id:
    inc    %rcx
    jmp    .F_k
.F_kd:

    # ---- clear G ----
    mov    -48(%rbp), %rax
    imul   -72(%rbp), %rax
    mov    %r11, %rdi
    mov    %rax, %rcx
    xorpd  %xmm0, %xmm0
.LcG:
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jg     .LcG

    # ---- G = E * F ----
    mov    64(%rbp), %r10
    xor    %rcx, %rcx
.G_k:
    cmp    -56(%rbp), %rcx
    jge    .G_kd
    mov    %rcx, %r8
    imul   -72(%rbp), %r8
    lea    (%r10,%r8,8), %r8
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
    lea    (%r11,%rax,8), %rsi
    mov    %r8, %rbx
    mov    %rsi, %r9
    mov    -72(%rbp), %rsi
.G_j:
    cmp    $4, %rsi
    jl     .G_jt
    movupd (%rbx), %xmm1
    movupd 16(%rbx), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    movupd (%r9), %xmm3
    movupd 16(%r9), %xmm4
    addpd  %xmm1, %xmm3
    addpd  %xmm2, %xmm4
    movupd %xmm3, (%r9)
    movupd %xmm4, 16(%r9)
    add    $32, %rbx
    add    $32, %r9
    sub    $4, %rsi
    jmp    .G_j
.G_jt:
    test   %rsi, %rsi
    jz     .G_jd
    movsd  (%rbx), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%r9), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%r9)
    add    $8, %rbx
    add    $8, %r9
    dec    %rsi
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
