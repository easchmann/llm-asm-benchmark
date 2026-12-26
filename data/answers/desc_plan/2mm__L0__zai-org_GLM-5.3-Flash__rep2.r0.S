# void mm2(long ni, long nj, long nk, long nl,
#           double alpha, double beta,
#           double *tmp, const double *A, const double *B,
#           const double *C, double *D)
#
# System V AMD64:
#   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#   stack args after return address: B=[rsp+8] C=[rsp+16] D=[rsp+24]

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp

    # save integer args / pointers
    mov rbx, rdi                  # rbx = ni
    mov r12, rsi                  # r12 = nj
    mov r13, rdx                  # r13 = nk (phase 1)
    mov r14, rcx                  # r14 = nl
    mov r10, [rsp+56]             # r10 = B
    # r8 = tmp, r9 = A (kept from entry)

    vbroadcastsd ymm0, xmm0       # ymm0 = alpha in all lanes
    vbroadcastsd ymm1, xmm1       # ymm1 = beta in all lanes

# ---------------- PHASE 1 ----------------
# tmp row i (axis j, contiguous) is zeroed, then for each k:
#   s = alpha * A[i][k];  tmp_row[j] += s * B[k][j]  for all j
    mov r15, r12
    and r15, -4
    shl r15, 3                    # r15 = (nj & ~3) * 8  (vector part length)
    lea r11, [r12*8]              # r11 = nj * 8 (full row length in bytes)

    mov rax, r9                   # rax = current A row
    mov rcx, r8                   # rcx = current tmp row
    vxorps xmm7, xmm7, xmm7       # ymm7/xmm7 = 0.0
    xor ebp, ebp                  # i = 0
.Li1:
    # ---- zero tmp row i ----
    xor edi, edi
.Lz1v:
    cmp rdi, r15
    je .Lz1s
    vmovups [rcx + rdi], ymm7
    add rdi, 32
    jmp .Lz1v
.Lz1s:
    cmp rdi, r11
    je .Lk1init
    vmovsd [rcx + rdi], xmm7
    add rdi, 8
    jmp .Lz1s

.Lk1init:
    mov rsi, r10                  # rsi = current B row
    xor edx, edx                  # k = 0
.Lk1:
    cmp rdx, r13
    je .Li1next
    vmulsd xmm6, xmm0, [rax + rdx*8]   # xmm6 = alpha * A[i][k]
    vbroadcastsd ymm6, xmm6            # broadcast s (AVX2 reg form)
    xor edi, edi
.Lj1v:
    cmp rdi, r15
    je .Lj1s
    vmovups ymm3, [rsi + rdi]
    vmulpd ymm3, ymm3, ymm6
    vmovups ymm4, [rcx + rdi]
    vaddpd ymm4, ymm4, ymm3
    vmovups [rcx + rdi], ymm4
    add rdi, 32
    jmp .Lj1v
.Lj1s:
    cmp rdi, r11
    je .Lk1next
    vmulsd xmm3, xmm6, [rsi + rdi]     # s * B[k][j]
    vaddsd xmm4, xmm3, [rcx + rdi]     # tmp[j] + s*B[k][j]
    vmovsd [rcx + rdi], xmm4
    add rdi, 8
    jmp .Lj1s
.Lk1next:
    lea rsi, [rsi + r12*8]             # advance to next B row
    inc rdx
    jmp .Lk1
.Li1next:
    lea rax, [rax + r13*8]             # advance to next A row
    lea rcx, [rcx + r12*8]             # advance to next tmp row
    inc rbp
    cmp rbp, rbx
    jne .Li1

# ---------------- PHASE 2 ----------------
# D row i (axis j, contiguous): scale by beta, then for each k:
#   s = tmp[i][k];  D_row[j] += s * C[k][j]  for all j
    mov r11, [rsp+64]             # r11 = C
    mov r10, [rsp+72]             # r10 = D
    mov r15, r14
    and r15, -4
    shl r15, 3                    # r15 = (nl & ~3) * 8
    lea r13, [r14*8]              # r13 = nl * 8 (full row length in bytes)

    mov rax, r8                   # rax = current tmp row
    mov rcx, r10                  # rcx = current D row
    xor ebp, ebp                  # i = 0
.Li2:
    # ---- scale D row by beta ----
    xor edi, edi
.Ls2v:
    cmp rdi, r15
    je .Ls2s
    vmovups ymm3, [rcx + rdi]
    vmulpd ymm3, ymm3, ymm1
    vmovups [rcx + rdi], ymm3
    add rdi, 32
    jmp .Ls2v
.Ls2s:
    cmp rdi, r13
    je .Lk2init
    vmulsd xmm3, xmm1, [rcx + rdi]
    vmovsd [rcx + rdi], xmm3
    add rdi, 8
    jmp .Ls2s

.Lk2init:
    mov rsi, r11                  # rsi = current C row
    xor edx, edx                  # k = 0
.Lk2:
    cmp rdx, r12
    je .Li2next
    vbroadcastsd ymm6, qword ptr [rax + rdx*8]   # ymm6 = tmp[i][k]
    xor edi, edi
.Lj2v:
    cmp rdi, r15
    je .Lj2s
    vmovups ymm3, [rsi + rdi]
    vmulpd ymm3, ymm3, ymm6
    vmovups ymm4, [rcx + rdi]
    vaddpd ymm4, ymm4, ymm3
    vmovups [rcx + rdi], ymm4
    add rdi, 32
    jmp .Lj2v
.Lj2s:
    cmp rdi, r13
    je .Lk2next
    vmulsd xmm3, xmm6, [rsi + rdi]     # s * C[k][j]
    vaddsd xmm4, xmm3, [rcx + rdi]     # D[j] + s*C[k][j]
    vmovsd [rcx + rdi], xmm4
    add rdi, 8
    jmp .Lj2s
.Lk2next:
    lea rsi, [rsi + r14*8]             # advance to next C row
    inc rdx
    jmp .Lk2
.Li2next:
    lea rax, [rax + r12*8]             # advance to next tmp row
    lea rcx, [rcx + r14*8]             # advance to next D row
    inc rbp
    cmp rbp, rbx
    jne .Li2

    vzeroupper
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size mm2, . - mm2
