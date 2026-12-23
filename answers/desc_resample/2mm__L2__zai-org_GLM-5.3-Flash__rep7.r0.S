# mm2: D = alpha * A*B*C + beta * D
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (row-major)
#
# Phase 1: tmp = alpha * (A*B)
#   For each row i of A: zero tmp row, then for each k add A[i,k]*(row k of B),
#   finally scale the row by alpha.
# Phase 2: D = tmp*C + beta*D
#   For each row i: scale D row by beta, then for each j add tmp[i,j]*(row j of C).
#
# Uses AVX (256-bit) for the vector bodies, AVX2 broadcasts for splatting.
# All loads/stores are unaligned; tails are handled element-wise.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi                  # ni
    mov r13, rsi                  # nj
    mov r14, rdx                  # nk
    mov r15, rcx                  # nl

    vmovapd xmm15, xmm1           # beta (scalar)
    vbroadcastsd ymm13, xmm0      # alpha (vector)
    vbroadcastsd ymm14, xmm15     # beta (vector)
    vxorpd ymm12, ymm12, ymm12    # zero (vector)

    mov r10, r8                   # r10 = current tmp row pointer
    mov r11, r9                   # r11 = current A row pointer

/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    xor r12d, r12d                # i = 0
.L1_i:
    cmp r12, rbx
    jae .L1_done

    mov rdi, r13
    shl rdi, 3                    # rdi = nj*8 (row size in bytes)
    lea rcx, [r10 + rdi]          # rcx = end of tmp row

    # ---- zero tmp row ----
    mov rax, r10
.L1_zv:
    mov rdx, rax
    add rdx, 32
    cmp rdx, rcx
    ja .L1_zs
    vmovupd [rax], ymm12
    add rax, 32
    jmp .L1_zv
.L1_zs:
    cmp rax, rcx
    jae .L1_zd
    vmovsd qword [rax], xmm12
    add rax, 8
    jmp .L1_zs
.L1_zd:

    # ---- tmp_row += A[i,k] * B[k,:] for all k ----
    xor esi, esi                  # k = 0
.L1_k:
    cmp rsi, r14
    jae .L1_kend

    vbroadcastsd ymm2, qword [r11 + rsi*8]   # ymm2 = A[i,k]
    mov rax, rsi
    imul rax, r13                 # k*nj
    mov rdx, [rbp+16]             # B base
    lea rdx, [rdx + rax*8]        # rdx = row k of B

    mov rax, r10
.L1_mv:
    mov rdi, rax
    add rdi, 32
    cmp rdi, rcx
    ja .L1_ms
    vmovupd ymm0, [rax]           # tmp row chunk
    vmulpd ymm1, ymm2, [rdx]      # A[i,k] * B[k,j..j+3]
    vaddpd ymm0, ymm0, ymm1
    vmovupd [rax], ymm0
    add rax, 32
    add rdx, 32
    jmp .L1_mv
.L1_ms:
    cmp rax, rcx
    jae .L1_md
    vmovsd xmm1, qword [rax]      # tmp[i,j]
    vmulsd xmm1, xmm1, xmm2       # += A[i,k]*B[k,j]
    vaddsd xmm1, xmm1, qword [rdx]
    vmovsd qword [rax], xmm1
    add rax, 8
    add rdx, 8
    jmp .L1_ms
.L1_md:
    add rsi, 1
    jmp .L1_k
.L1_kend:

    # ---- scale tmp row by alpha ----
    mov rax, r10
.L1_sv:
    mov rdi, rax
    add rdi, 32
    cmp rdi, rcx
    ja .L1_ss
    vmovupd ymm0, [rax]
    vmulpd ymm0, ymm0, ymm13
    vmovupd [rax], ymm0
    add rax, 32
    jmp .L1_sv
.L1_ss:
    cmp rax, rcx
    jae .L1_sd
    vmovsd xmm1, qword [rax]
    vmulsd xmm1, xmm1, xmm0       # xmm0 = alpha
    vmovsd qword [rax], xmm1
    add rax, 8
    jmp .L1_ss
.L1_sd:

    add r12, 1
    lea r10, [r10 + r13*8]        # next tmp row
    lea r11, [r11 + r14*8]        # next A row
    jmp .L1_i
.L1_done:

/* ---------------- Phase 2: D = tmp * C + beta * D ---------------- */
    mov r10, r8                   # r10 = current tmp row pointer (restart)
    mov r11, [rbp+32]             # r11 = current D row pointer
    xor r12d, r12d                # i = 0
.L2_i:
    cmp r12, rbx
    jae .L2_done

    # ---- scale D row by beta in place ----
    mov rdi, r15
    shl rdi, 3                    # rdi = nl*8
    lea rcx, [r11 + rdi]          # rcx = end of D row
    mov rax, r11
.L2_bv:
    mov rdx, rax
    add rdx, 32
    cmp rdx, rcx
    ja .L2_bs
    vmovupd ymm0, [rax]
    vmulpd ymm0, ymm0, ymm14
    vmovupd [rax], ymm0
    add rax, 32
    jmp .L2_bv
.L2_bs:
    cmp rax, rcx
    jae .L2_bd
    vmovsd xmm0, qword [rax]
    vmulsd xmm0, xmm0, xmm15
    vmovsd qword [rax], xmm0
    add rax, 8
    jmp .L2_bs
.L2_bd:

    # ---- D_row += tmp[i,j] * C[j,:] for all j ----
    xor esi, esi                  # j = 0
.L2_j:
    cmp rsi, r13
    jae .L2_jend

    vbroadcastsd ymm2, qword [r10 + rsi*8]   # ymm2 = tmp[i,j]
    mov rax, rsi
    imul rax, r15                 # j*nl
    mov rdx, [rbp+24]             # C base
    lea rdx, [rdx + rax*8]        # rdx = row j of C

    mov rax, r11
.L2_cv:
    mov rdi, rax
    add rdi, 32
    cmp rdi, rcx
    ja .L2_cs
    vmovupd ymm0, [rax]           # D row chunk (beta*D so far)
    vmulpd ymm1, ymm2, [rdx]      # tmp[i,j] * C[j,l..l+3]
    vaddpd ymm0, ymm0, ymm1
    vmovupd [rax], ymm0
    add rax, 32
    add rdx, 32
    jmp .L2_cv
.L2_cs:
    cmp rax, rcx
    jae .L2_cd
    vmovsd xmm0, qword [rdx]      # C[j,l]
    vmulsd xmm0, xmm0, xmm2       # tmp[i,j]*C[j,l]
    vaddsd xmm0, xmm0, qword [rax]
    vmovsd qword [rax], xmm0
    add rax, 8
    add rdx, 8
    jmp .L2_cs
.L2_cd:
    add rsi, 1
    jmp .L2_j
.L2_jend:

    add r12, 1
    lea r10, [r10 + r13*8]        # next tmp row
    lea r11, [r11 + r15*8]        # next D row
    jmp .L2_i
.L2_done:

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
    .size mm2, .-mm2
