# mm3.s — E = A*B, F = C*D, G = E*F  (row-major doubles)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX (256-bit). No AVX-512. No external calls.

    .text
    .globl mm3
    .type  mm3, @function

# ---------------------------------------------------------------------------
# Macro MM:  dst(rows,cols) = A(rows,kdim) * B(kdim,cols)
# Row-major, element (i,j) at i*cols + j (doubles).
# Algorithm: for each output row i: zero it, then for each k broadcast
# A[i][k] and scale-add the full B row k into the output row
# (vectorized 4-wide over j, scalar tail).
#
# Inputs (set by macro):  %r13 rows, %r14 cols, %r15 kdim,
#                         %rbx = A, %r12 = B, %rbp = dst
# Clobbers: %rax %rcx %rdx %rsi %rdi %r8 %r9 %r10 %r11, %xmm/%ymm0-3
# ---------------------------------------------------------------------------
.macro MM rows, cols, kdim, Ap, Bp, Dp
    mov     \rows, %r13                 # rows
    mov     \cols, %r14                 # cols
    mov     \kdim, %r15                 # kdim
    mov     \Ap, %rbx                   # A
    mov     \Bp, %r12                   # B
    mov     \Dp, %rbp                   # dst

    mov     %r13, %r10                  # i = rows
    mov     %rbx, %rsi                  # cursor into A (row start)
    mov     %rbp, %r9                   # cursor into dst (row start)
.L\@i_loop:
    # ---- zero dst row (i) ----
    mov     %r14, %rcx                  # rcx = cols
    mov     %r9, %rdx                   # rdx = dst row
    vxorpd  %xmm3, %xmm3, %xmm3         # ymm3 = 0
.L\@zv:
    cmp     $4, %rcx
    jb      .L\@zt
    vmovupd %ymm3, (%rdx)
    sub     $4, %rcx
    add     $32, %rdx
    jmp     .L\@zv
.L\@zt:
    test    %rcx, %rcx
    jz      .L\@zdone
    vmovsd  %xmm3, (%rdx)
    add     $8, %rdx
    dec     %rcx
    jmp     .L\@zt
.L\@zdone:

    # ---- k loop: add A[i][k] * B[k][:] into dst row ----
    mov     %r15, %rdi                  # k = kdim
    mov     %rsi, %r8                   # r8 = &A[i][k], advances 8 bytes/k
    mov     %r12, %r11                  # r11 = &B[k][0], advances a row/k
.L\@k_loop:
    vbroadcastsd (%r8), %ymm0           # ymm0 = A[i][k]

    # vectorized over j, 4 doubles at a time
    mov     %r14, %rcx
    shr     $2, %rcx                    # rcx = cols / 4
    mov     %r9, %rdx                   # rdx = dst row cursor
    test    %rcx, %rcx
    jz      .L\@jt
.L\@jv:
    vmovupd (%r11), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    add     $32, %r11
    add     $32, %rdx
    dec     %rcx
    jnz     .L\@jv
.L\@jt:
    # scalar tail (cols % 4)
    mov     %r14, %rcx
    and     $3, %rcx
    jz      .L\@knext
.L\@js:
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%rdx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    add     $8, %r11
    add     $8, %rdx
    dec     %rcx
    jnz     .L\@js
.L\@knext:
    add     $8, %r8                     # next A element
    dec     %rdi
    jnz     .L\@k_loop

    # ---- advance to next output row ----
    mov     %r14, %rax
    shl     $3, %rax
    add     %rax, %r9                   # dst cursor += cols*8
    mov     %r15, %rax
    shl     $3, %rax
    add     %rax, %rsi                  # A cursor += kdim*8 (next A row)
    dec     %r10
    jnz     .L\@i_loop
.endm

# ---------------------------------------------------------------------------
mm3:
    # %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E
    # stack: 8(%rsp)=A 16(%rsp)=B 24(%rsp)=F 32(%rsp)=C 40(%rsp)=D 48(%rsp)=G
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp                   # frame of 96 bytes (local slots)

    # stack args now at (8 + 144) = 152(%rsp) .. 192(%rsp)
    mov     %rdi, 0(%rsp)               # ni
    mov     %rsi, 8(%rsp)               # nj
    mov     %rdx, 16(%rsp)              # nk
    mov     %rcx, 24(%rsp)              # nl
    mov     %r8,  32(%rsp)              # nm
    mov     152(%rsp), %rax
    mov     %rax, 40(%rsp)              # A
    mov     160(%rsp), %rax
    mov     %rax, 48(%rsp)              # B
    mov     168(%rsp), %rax
    mov     %rax, 56(%rsp)              # F
    mov     176(%rsp), %rax
    mov     %rax, 64(%rsp)              # C
    mov     184(%rsp), %rax
    mov     %rax, 72(%rsp)              # D
    mov     192(%rsp), %rax
    mov     %rax, 80(%rsp)              # G
    mov     %r9,  88(%rsp)              # E

    # 1) E (ni x nj) = A (ni x nk) * B (nk x nj)
    MM      0(%rsp), 8(%rsp),  16(%rsp), 40(%rsp), 48(%rsp), 88(%rsp)
    # 2) F (nj x nl) = C (nj x nm) * D (nm x nl)
    MM      8(%rsp), 24(%rsp), 32(%rsp), 64(%rsp), 72(%rsp), 56(%rsp)
    # 3) G (ni x nl) = E (ni x nj) * F (nj x nl)
    MM      0(%rsp), 24(%rsp), 8(%rsp),  88(%rsp), 56(%rsp), 80(%rsp)

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm3, .-mm3
