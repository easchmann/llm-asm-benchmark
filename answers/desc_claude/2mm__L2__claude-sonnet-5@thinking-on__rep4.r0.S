.text
.globl mm2
.type mm2,@function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # nl
    mov %r8, %rbx       # tmp
    mov %r9, %rbp       # A
    mov 56(%rsp), %r10  # B  (7th int arg)
    mov 64(%rsp), %r11  # C  (8th int arg)
    mov 72(%rsp), %r9   # D  (9th int arg)

    movsd %xmm0, %xmm14  # alpha
    movsd %xmm1, %xmm15  # beta

    # ---- Step 1: tmp = alpha * A * B ----
    xor %rax, %rax          # i = 0
.Ls1_i:
    cmp %r12, %rax
    jge .Ls1_i_end
    xor %rcx, %rcx          # j = 0
.Ls1_j:
    cmp %r13, %rcx
    jge .Ls1_j_end
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rdx, %rdx          # k = 0
.Ls1_k:
    cmp %r14, %rdx
    jge .Ls1_k_end
    mov %rax, %rsi
    imul %r14, %rsi          # i*nk
    add %rdx, %rsi           # i*nk+k
    movsd (%rbp,%rsi,8), %xmm1   # A[i][k]

    mov %rdx, %rdi
    imul %r13, %rdi           # k*nj
    add %rcx, %rdi            # k*nj+j
    movsd (%r10,%rdi,8), %xmm2  # B[k][j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rdx
    jmp .Ls1_k
.Ls1_k_end:
    mulsd %xmm14, %xmm0       # *alpha
    mov %rax, %rsi
    imul %r13, %rsi            # i*nj
    add %rcx, %rsi             # i*nj+j
    movsd %xmm0, (%rbx,%rsi,8)

    inc %rcx
    jmp .Ls1_j
.Ls1_j_end:
    inc %rax
    jmp .Ls1_i
.Ls1_i_end:

    # ---- Step 2: D = tmp * C + beta * D ----
    xor %rax, %rax            # i = 0
.Ls2_i:
    cmp %r12, %rax
    jge .Ls2_i_end

    mov %rax, %rsi
    imul %r15, %rsi             # i*nl

    xor %rdi, %rdi              # l = 0
.Ls2_scale:
    cmp %r15, %rdi
    jge .Ls2_scale_end
    mov %rsi, %r8
    add %rdi, %r8
    movsd (%r9,%r8,8), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r9,%r8,8)
    inc %rdi
    jmp .Ls2_scale
.Ls2_scale_end:

    xor %rcx, %rcx               # j = 0
.Ls2_j:
    cmp %r13, %rcx
    jge .Ls2_j_end

    mov %rax, %rdx
    imul %r13, %rdx               # i*nj
    add %rcx, %rdx
    movsd (%rbx,%rdx,8), %xmm1     # tmp[i][j]

    mov %rcx, %rdx
    imul %r15, %rdx                # j*nl

    xor %rdi, %rdi                 # l = 0
.Ls2_l:
    cmp %r15, %rdi
    jge .Ls2_l_end

    mov %rdx, %r8
    add %rdi, %r8
    movsd (%r11,%r8,8), %xmm2       # C[j][l]
    mulsd %xmm1, %xmm2

    mov %rsi, %r8
    add %rdi, %r8
    movsd (%r9,%r8,8), %xmm3         # D[i][l]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%r8,8)

    inc %rdi
    jmp .Ls2_l
.Ls2_l_end:
    inc %rcx
    jmp .Ls2_j
.Ls2_j_end:
    inc %rax
    jmp .Ls2_i
.Ls2_i_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size mm2, .-mm2
