# mm2: D = alpha * A * B * C + beta * D
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register use after the prologue:
#   r12 = ni, r13 = nj, r14 = nk, r15 = nl
#   rbx = tmp, rbp = A, r10 = B, r11 = C
#   xmm0 = alpha, xmm1 = beta
# Stack arguments B, C, D are read from 56(%rsp), 64(%rsp), 72(%rsp)
# after six callee-saved pushes.

    .text
    .globl mm2
    .type mm2, @function

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    mov %r8,  %rbx          # tmp
    mov %r9,  %rbp          # A
    mov 56(%rsp), %r10      # B
    mov 64(%rsp), %r11      # C

    # ---- Step 0: tmp[0 .. ni*nj) = 0 ----
    mov %r12, %rcx
    imul %r13, %rcx         # ni*nj (>= 1)
    mov %rbx, %rdi
    pxor %xmm2, %xmm2
.Lzero:
    movsd %xmm2, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .Lzero

    # ---- Step 1: tmp = alpha * A * B ----
    # for i, for k: a = alpha * A[i][k]; for j: tmp[i][j] += a * B[k][j]
    xor %r8, %r8            # i = 0
.L1i:
    cmp %r12, %r8
    jge .L1end
    xor %r9, %r9            # k = 0
.L1k:
    cmp %r14, %r9
    jge .L1kend

    # xmm3 = alpha * A[i*nk + k]
    mov %r8, %rax
    imul %r14, %rax
    add %r9, %rax
    movsd (%rbp,%rax,8), %xmm3
    mulsd %xmm0, %xmm3

    # rdi = &tmp[i][0]
    mov %r8, %rax
    imul %r13, %rax
    lea (%rbx,%rax,8), %rdi

    # rcx = &B[k][0]
    mov %r9, %rax
    imul %r13, %rax
    lea (%r10,%rax,8), %rcx

    mov %r13, %rdx          # j counter = nj
.L1j:
    movsd (%rcx), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%rdi), %xmm4
    movsd %xmm4, (%rdi)
    add $8, %rcx
    add $8, %rdi
    dec %rdx
    jnz .L1j

    inc %r9
    jmp .L1k
.L1kend:
    inc %r8
    jmp .L1i
.L1end:

    # ---- Step 2a: D = beta * D ----
    mov 72(%rsp), %rdi      # D
    mov %r12, %rcx
    imul %r15, %rcx         # ni*nl (>= 1)
.L2s:
    movsd (%rdi), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .L2s

    # ---- Step 2b: D += tmp * C ----
    # for i, for j: t = tmp[i][j]; for l: D[i][l] += t * C[j][l]
    xor %r8, %r8            # i = 0
.L2i:
    cmp %r12, %r8
    jge .L2end
    xor %r9, %r9            # j = 0
.L2j:
    cmp %r13, %r9
    jge .L2jend

    # xmm3 = tmp[i*nj + j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%rbx,%rax,8), %xmm3

    # rcx = &C[j][0]
    mov %r9, %rax
    imul %r15, %rax
    lea (%r11,%rax,8), %rcx

    # rdi = &D[i][0]
    mov %r8, %rax
    imul %r15, %rax
    mov 72(%rsp), %rdi
    lea (%rdi,%rax,8), %rdi

    mov %r15, %rdx          # l counter = nl
.L2l:
    movsd (%rcx), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%rdi), %xmm4
    movsd %xmm4, (%rdi)
    add $8, %rcx
    add $8, %rdi
    dec %rdx
    jnz .L2l

    inc %r9
    jmp .L2j
.L2jend:
    inc %r8
    jmp .L2i
.L2end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
