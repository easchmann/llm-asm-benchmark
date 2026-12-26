    .text
    .globl mm2
    .type mm2,@function
mm2:
    # Read stack arguments (B, C, D) before any pushes change %rsp.
    # At entry: 0(%rsp)=return addr, 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
    mov 8(%rsp), %r10    # B
    mov 16(%rsp), %r11   # C
    mov 24(%rsp), %rax   # D

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12       # ni
    mov %rsi, %r13       # nj
    mov %rdx, %r14       # nk
    mov %rcx, %r15       # nl
    mov %r8,  %rbx       # tmp
    mov %r9,  %rbp       # A
    # r10 = B, r11 = C, rax = D
    # xmm0 = alpha, xmm1 = beta  (kept untouched throughout)

    # ---------------------------------------------------------
    # Loop 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ---------------------------------------------------------
    xor %rdi, %rdi               # i = 0
.Li1:
    cmp %r12, %rdi
    jge .Li1_end
    xor %rsi, %rsi               # j = 0
.Lj1:
    cmp %r13, %rsi
    jge .Lj1_end
    pxor %xmm2, %xmm2            # sum = 0
    xor %rdx, %rdx               # k = 0
.Lk1:
    cmp %r14, %rdx
    jge .Lk1_end
    mov %rdi, %r8
    imul %r14, %r8               # r8 = i*nk
    add %rdx, %r8                # r8 = i*nk + k
    movsd (%rbp,%r8,8), %xmm3    # A[i][k]
    mov %rdx, %r9
    imul %r13, %r9               # r9 = k*nj
    add %rsi, %r9                # r9 = k*nj + j
    movsd (%r10,%r9,8), %xmm4    # B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %rdx
    jmp .Lk1
.Lk1_end:
    mulsd %xmm0, %xmm2           # scale by alpha
    mov %rdi, %rcx
    imul %r13, %rcx              # rcx = i*nj
    add %rsi, %rcx               # rcx = i*nj + j
    movsd %xmm2, (%rbx,%rcx,8)   # tmp[i][j] = sum
    inc %rsi
    jmp .Lj1
.Lj1_end:
    inc %rdi
    jmp .Li1
.Li1_end:

    # ---------------------------------------------------------
    # Loop 2: D[i][l] = D[i][l]*beta + sum_j tmp[i][j]*C[j][l]
    # ---------------------------------------------------------
    xor %rdi, %rdi               # i = 0
.Li2:
    cmp %r12, %rdi
    jge .Li2_end

    # scale D row by beta
    xor %rsi, %rsi               # l = 0
.Lscale:
    cmp %r15, %rsi
    jge .Lscale_end
    mov %rdi, %rcx
    imul %r15, %rcx              # rcx = i*nl
    add %rsi, %rcx               # rcx = i*nl + l
    movsd (%rax,%rcx,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rax,%rcx,8)
    inc %rsi
    jmp .Lscale
.Lscale_end:

    xor %rsi, %rsi                # j = 0
.Lj2:
    cmp %r13, %rsi
    jge .Lj2_end
    mov %rdi, %rcx
    imul %r13, %rcx               # rcx = i*nj
    add %rsi, %rcx                # rcx = i*nj + j
    movsd (%rbx,%rcx,8), %xmm2    # tmp[i][j]

    xor %rdx, %rdx                # l = 0
.Ll2:
    cmp %r15, %rdx
    jge .Ll2_end
    mov %rsi, %r8
    imul %r15, %r8                # r8 = j*nl
    add %rdx, %r8                 # r8 = j*nl + l
    movsd (%r11,%r8,8), %xmm3     # C[j][l]
    mulsd %xmm2, %xmm3            # tmp[i][j]*C[j][l]
    mov %rdi, %r9
    imul %r15, %r9                # r9 = i*nl
    add %rdx, %r9                 # r9 = i*nl + l
    movsd (%rax,%r9,8), %xmm4     # D[i][l]
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rax,%r9,8)     # store back
    inc %rdx
    jmp .Ll2
.Ll2_end:
    inc %rsi
    jmp .Lj2
.Lj2_end:
    inc %rdi
    jmp .Li2
.Li2_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
