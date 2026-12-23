# gemm: C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major (element (i,j) at i*cols + j).
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (no FMA, no AVX-512).

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # ---- argument setup ----
    mov %r8,  %rbx            # rbx = A (base, will track current row of A)
    mov %rcx, %rbp            # rbp = C (base, will track current row of C)
    mov %r9,  %r12            # r12 = B (base, constant)
    mov %rdx, %r13            # r13 = nk (k-loop limit)

    mov %rsi, %r14            # r14 = nj
    mov %rsi, %r15
    and $3, %r15              # r15 = nj & 3 (scalar tail count; equals nj when nj < 4)
    shl $3, %r14              # r14 = nj*8 (B/C row stride in bytes)

    mov %r13, %rdx
    shl $3, %rdx              # rdx = nk*8 (A row stride in bytes)
    mov %rdi, %r10            # r10 = ni (row counter)

    # ---- broadcast scalars (VEX-encoded, AVX2 register forms allowed) ----
    vbroadcastsd %xmm0, %ymm13    # alpha
    vbroadcastsd %xmm1, %ymm14    # beta

# ================= outer loop over rows i of C / A =================
.Lrow:
    # number of full groups of 4 chunks (16 columns): groups = (nj>>2)>>2 = nj>>4 = r14>>6
    mov %r14, %r11
    shr $6, %r11              # r11 = groups
    xor %r9, %r9              # r9  = column byte offset within current row (starts at 0)
    test %r11, %r11
    jz .Lchunks

# ---------- main loop: groups of 4 chunks (16 columns) ----------
.Lgroup:
    # accumulators = 0 (will hold sum_k a_ik * B[k][j..j+3])
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    # rsi = B + k=0 row + column offset
    mov %r12, %rsi
    add %r9, %rsi
    xor %rcx, %rcx            # rcx = k, ascending 0..nk-1
.Lgk:
    vbroadcastsd (%rbx,%rcx,8), %ymm4       # a_ik shared by all 4 chunks
    vmovupd (%rsi), %ymm5                   # B[k][j..j+3]
    vmovupd 32(%rsi), %ymm6                 # B[k][j+4..j+7]
    vmovupd 64(%rsi), %ymm7                 # B[k][j+8..j+11]
    vmovupd 96(%rsi), %ymm8                 # B[k][j+12..j+15]
    vmulpd %ymm4, %ymm5, %ymm9
    vmulpd %ymm4, %ymm6, %ymm10
    vmulpd %ymm4, %ymm7, %ymm11
    vmulpd %ymm4, %ymm8, %ymm12
    vaddpd %ymm9,  %ymm0, %ymm0
    vaddpd %ymm10, %ymm1, %ymm1
    vaddpd %ymm11, %ymm2, %ymm2
    vaddpd %ymm12, %ymm3, %ymm3
    add %r14, %rsi                          # next B row (advance by nj*8)
    inc %rcx
    cmp %r13, %rcx
    jb .Lgk
    # result = alpha*(AB) + beta*C_old
    vmulpd %ymm13, %ymm0, %ymm0
    vmulpd (%rbp,%r9), %ymm14, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r9)
    vmulpd %ymm13, %ymm1, %ymm1
    vmulpd 32(%rbp,%r9), %ymm14, %ymm9
    vaddpd %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, 32(%rbp,%r9)
    vmulpd %ymm13, %ymm2, %ymm2
    vmulpd 64(%rbp,%r9), %ymm14, %ymm9
    vaddpd %ymm9, %ymm2, %ymm2
    vmovupd %ymm2, 64(%rbp,%r9)
    vmulpd %ymm13, %ymm3, %ymm3
    vmulpd 96(%rbp,%r9), %ymm14, %ymm9
    vaddpd %ymm9, %ymm3, %ymm3
    vmovupd %ymm3, 96(%rbp,%r9)
    add $128, %r9                           # next group: +16 columns (bytes)
    dec %r11
    jnz .Lgroup

# ---------- leftover full 4-column chunks ( (nj>>2) & 3 of them ) ----------
.Lchunks:
    mov %r14, %rdi
    shr $5, %rdi
    and $3, %rdi              # rdi = leftover full chunks
    test %rdi, %rdi
    jz .Ltail
.Lchunk:
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r12, %rsi
    add %r9, %rsi             # rsi = B + column offset at k = 0
    xor %rcx, %rcx
.Lck:
    vbroadcastsd (%rbx,%rcx,8), %ymm4
    vmulpd (%rsi), %ymm4, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    add %r14, %rsi
    inc %rcx
    cmp %r13, %rcx
    jb .Lck
    vmulpd %ymm13, %ymm0, %ymm0           # alpha * (AB)
    vmulpd (%rbp,%r9), %ymm14, %ymm9      # beta * C_old
    vaddpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r9)
    add $32, %r9                          # next chunk: +4 columns
    dec %rdi
    jnz .Lchunk

# ---------- scalar tail: nj & 3 columns (entire row automatically when nj < 4) ----------
.Ltail:
    mov %r15, %r8
    test %r8, %r8
    jz .Lrowend
.Lscl:
    vxorpd %xmm2, %xmm2, %xmm2            # scalar accumulator (sum_k a_ik * b_kj)
    mov %r12, %rsi
    add %r9, %rsi                         # rsi = B[k=0][j]
    xor %rcx, %rcx
.Lsk:
    vmovsd (%rbx,%rcx,8), %xmm3           # a_ik
    vmulsd (%rsi), %xmm3, %xmm3           # a_ik * B[k][j]
    vaddsd %xmm3, %xmm2, %xmm2
    add %r14, %rsi
    inc %rcx
    cmp %r13, %rcx
    jb .Lsk
    vmulsd %xmm13, %xmm2, %xmm2           # alpha * (AB)
    vmulsd (%rbp,%r9), %xmm14, %xmm4      # beta * C_old
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp,%r9)
    add $8, %r9                           # next column
    dec %r8
    jnz .Lscl

# ---------- advance to next row ----------
.Lrowend:
    add %rdx, %rbx                        # A row += nk*8
    add %r14, %rbp                        # C row += nj*8
    dec %r10
    jnz .Lrow

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
