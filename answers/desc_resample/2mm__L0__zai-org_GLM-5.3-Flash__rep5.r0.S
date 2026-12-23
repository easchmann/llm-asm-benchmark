# mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#     double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes: tmp = alpha * A * B  (ni x nj), then D = beta * D + tmp * C  (ni x nl)
# GNU assembler, AT&T syntax, System V x86-64, AVX/AVX2 (no AVX-512).

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    # after 6 pushes: return address at [rsp+48]; stack args:
    #   B at [rsp+56], C at [rsp+64], D at [rsp+72]

    mov r15, rdi                 # ni
    mov r14, rsi                 # nj
    mov r12, rdx                 # nk
    mov r13, rcx                 # nl
    mov rbx, r8                  # tmp base
    mov r10, r9                  # A base
    mov r9, [rsp+56]             # B base
    vbroadcastsd ymm2, xmm0      # alpha in all lanes

# ---------------- Part 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------------

    xor r11d, r11d               # i = 0
.Li1:
    cmp r11, r15
    jge .Lp1done
    # rbp = tmp row i
    mov rax, r11
    imul rax, r14
    lea rbp, [rbx + rax*8]
    # zero tmp row (nj doubles = 2*nj quadwords)
    mov rdi, rbp
    lea rcx, [r14+r14]
    xor eax, eax
    rep stosq
    # rsi = A row i
    mov rax, r11
    imul rax, r12
    lea rsi, [r10 + rax*8]
    xor r8d, r8d                 # k = 0
.Lk1:
    cmp r8, r12
    jge .Lnexti1
    # rdx = B row k
    mov rax, r8
    imul rax, r14
    lea rdx, [r9 + rax*8]
    vbroadcastsd ymm4, QWORD PTR [rsi + r8*8]   # A[i][k] broadcast
    vmulpd ymm4, ymm4, ymm2                     # alpha * A[i][k] in all lanes
    mov rdi, rbp                 # walking pointer into tmp row
    mov rax, r14                 # remaining columns
.Lv1:
    cmp rax, 4
    jl .Ls1
    vmovupd ymm0, [rdx]
    vmulpd ymm0, ymm0, ymm4
    vaddpd ymm0, ymm0, [rdi]
    vmovupd [rdi], ymm0
    add rdx, 32
    add rdi, 32
    sub rax, 4
    jmp .Lv1
.Ls1:
    test rax, rax
    jle .Lendk1
    vmovsd xmm0, QWORD PTR [rdx]
    vmulsd xmm0, xmm0, xmm4
    vaddsd xmm0, xmm0, [rdi]
    vmovsd QWORD PTR [rdi], xmm0
    add rdx, 8
    add rdi, 8
    dec rax
    jmp .Ls1
.Lendk1:
    inc r8
    jmp .Lk1
.Lnexti1:
    inc r11
    jmp .Li1
.Lp1done:

# ---------------- Part 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----------------

    mov r10, [rsp+64]            # C base
    mov r9, [rsp+72]             # D base
    vbroadcastsd ymm3, xmm1      # beta in all lanes
    xor r11d, r11d               # i = 0
.Li2:
    cmp r11, r15
    jge .Ldone
    # rsi = tmp row i, rdx = D row i
    mov rax, r11
    imul rax, r14
    lea rsi, [rbx + rax*8]
    mov rax, r11
    imul rax, r13
    lea rdx, [r9 + rax*8]
    # scale whole D row by beta
    mov rdi, rdx
    mov rcx, r13
.Lb2:
    cmp rcx, 4
    jl .Lbs
    vmovupd ymm0, [rdi]
    vmulpd ymm0, ymm0, ymm3
    vmovupd [rdi], ymm0
    add rdi, 32
    sub rcx, 4
    jmp .Lb2
.Lbs:
    test rcx, rcx
    jle .Lbdone
    vmovsd xmm0, QWORD PTR [rdi]
    vmulsd xmm0, xmm0, xmm1
    vmovsd QWORD PTR [rdi], xmm0
    add rdi, 8
    dec rcx
    jmp .Lbs
.Lbdone:
    xor r8d, r8d                 # k = 0
.Lk2:
    cmp r8, r14
    jge .Lnexti2
    vbroadcastsd ymm4, QWORD PTR [rsi + r8*8]   # tmp[i][k] broadcast
    # rdi = C row k
    mov rax, r8
    imul rax, r13
    lea rdi, [r10 + rax*8]
    mov rbp, rdx                 # walking pointer into D row
    mov rcx, r13
.Lv2:
    cmp rcx, 4
    jl .Ls2
    vmovupd ymm0, [rdi]
    vmulpd ymm0, ymm0, ymm4
    vaddpd ymm1, ymm0, [rbp]
    vmovupd [rbp], ymm1
    add rdi, 32
    add rbp, 32
    sub rcx, 4
    jmp .Lv2
.Ls2:
    test rcx, rcx
    jle .Lendk2
    vmovsd xmm0, QWORD PTR [rdi]
    vmulsd xmm0, xmm0, xmm4
    vaddsd xmm0, xmm0, [rbp]
    vmovsd QWORD PTR [rbp], xmm0
    add rdi, 8
    add rbp, 8
    dec rcx
    jmp .Ls2
.Lendk2:
    inc r8
    jmp .Lk2
.Lnexti2:
    inc r11
    jmp .Li2
.Ldone:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
    .size mm2, .-mm2
