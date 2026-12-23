# mm2 - matrix-matrix multiply with alpha/beta scalars.
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# Phase 2: D[i][j]  = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# Vectorized over the trailing (j) dimension with AVX, 4 doubles at a time,
# scalar cleanup for the remainder. Uses the AVX2 register-broadcast form.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Integer args: ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9
    # Stack args (after push rbp): B=[rbp+16], C=[rbp+24], D=[rbp+32]
    mov  rbx, rdi                 # rbx = ni
    mov  r12, rsi                 # r12 = nj
    mov  r13, rdx                 # r13 = nk
    mov  r14, rcx                 # r14 = nl
    mov  r10, r8                  # r10 = tmp (row base, advances per i)
    mov  rax, r9                  # rax = A element pointer (advances per i/k)
    mov  r15, [rbp+16]            # r15 = B base
    mov  rcx, [rbp+24]            # rcx = C base
    vmovapd xmm15, xmm0           # xmm15 = alpha (low lane)
    vbroadcastsd ymm14, xmm1      # ymm14 = beta broadcast

############################
# Phase 1: tmp = alpha * A * B
############################
    xor  edi, edi                 # i = 0
.Li1:
    mov  rsi, r15                 # rsi = B row base for current k

    # Zero the tmp row for this i
    vxorpd ymm1, ymm1, ymm1
    mov  r8, r10                  # r8 = tmp row pointer
    mov  r11, r12                 # r11 = remaining j count = nj
.Lz1:
    cmp  r11, 4
    jl   .Lzt1
    vmovupd [r8], ymm1
    add  r8, 32
    sub  r11, 4
    jmp  .Lz1
.Lzt1:
    test r11, r11
    jz   .Lki1
.Lzs1:
    vmovsd [r8], xmm1             # store 0.0
    add  r8, 8
    dec  r11
    jnz  .Lzs1

.Lki1:
    xor  edx, edx                 # k = 0
.Lk1:
    cmp  rdx, r13
    jge  .Lke1
    # s = alpha * A[i][k], broadcast to all lanes
    vmovsd xmm2, [rax]
    vmulsd xmm2, xmm2, xmm15
    vbroadcastsd ymm0, xmm2
    # tmp[j..j+3] += s * B[k][j..j+3] for the whole row
    mov  r8, r10                  # r8 = tmp row pointer
    mov  r9, rsi                  # r9 = B row pointer
    mov  r11, r12                 # j = nj
.Lj1:
    cmp  r11, 4
    jl   .Ljt1
    vmovupd ymm3, [r8]
    vmulpd  ymm4, ymm0, [r9]
    vaddpd  ymm3, ymm3, ymm4
    vmovupd [r8], ymm3
    add  r8, 32
    add  r9, 32
    sub  r11, 4
    jmp  .Lj1
.Ljt1:
    test r11, r11
    jz   .Lkn1
.Ljs1:
    vmovsd xmm3, [r8]
    vmulsd xmm3, xmm3, xmm0       # s * B[k][j]
    vaddsd xmm3, xmm3, [r8]
    vmovsd [r8], xmm3
    add  r8, 8
    add  r9, 8
    dec  r11
    jnz  .Ljs1
.Lkn1:
    add  rax, 8                   # next A element (this row has nk elements,
                                  # so rax ends up at the next row start)
    lea  rsi, [rsi + r12*8]       # next B row base
    inc  rdx
    jmp  .Lk1
.Lke1:
    lea  r10, [r10 + r12*8]       # next tmp row base
    inc  rdi
    cmp  rdi, rbx
    jl   .Li1

############################
# Phase 2: D = beta * D + tmp * C
############################
    mov  r9, [rbp+32]             # r9 = D row base (advances per i)
    xor  edi, edi                 # i = 0
.Li2:
    mov  r11, r14                 # j = nl
    xor  edx, edx                 # rdx = byte offset of j within the row
.Lj2:
    cmp  r11, 4
    jl   .Ljt2
    vmovupd ymm1, [r9 + rdx]
    vmulpd  ymm1, ymm1, ymm14     # beta * D[i][j..j+3]
    mov  rax, rcx                 # rax = C row base (advances per k)
    xor  esi, esi                 # k = 0
.Lk2:
    cmp  rsi, r13
    jge  .Lke2
    vbroadcastsd ymm0, QWORD PTR [r10 + rsi*8]  # tmp[i][k]
    vmulpd  ymm2, ymm0, [rax + rdx]
    vaddpd  ymm1, ymm1, ymm2
    lea  rax, [rax + r14*8]       # next C row
    inc  rsi
    jmp  .Lk2
.Lke2:
    vmovupd [r9 + rdx], ymm1
    add  rdx, 32
    sub  r11, 4
    jmp  .Lj2
.Ljt2:
    test r11, r11
    jz   .Lin2
    # scalar: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    vmovsd xmm3, [r9 + rdx]
    vmulsd xmm3, xmm3, xmm14
    mov  rax, rcx
    xor  esi, esi
.Lks2:
    cmp  rsi, r13
    jge  .Lkes2
    vmovsd xmm4, [r10 + rsi*8]    # tmp[i][k]
    vmulsd xmm4, xmm4, [rax + rdx]# * C[k][j]
    vaddsd xmm3, xmm3, xmm4
    lea  rax, [rax + r14*8]
    inc  rsi
    jmp  .Lks2
.Lkes2:
    vmovsd [r9 + rdx], xmm3
    add  rdx, 8
    dec  r11
    jmp  .Ljt2
.Lin2:
    lea  r9,  [r9  + r14*8]       # next D row base
    lea  r10, [r10 + r12*8]       # next tmp row base
    inc  rdi
    cmp  rdi, rbx
    jl   .Li2

    vzeroupper
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret
.Lfe1:
    .size mm2, .Lfe1-mm2
