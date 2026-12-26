# gemm: C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major (element (i,j) at i*cols + j).
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (no FMA, no AVX-512).
#
# Strategy: process each row of C in tiers:
#   - groups of 4 AVX chunks (16 columns) with 4 independent accumulators
#   - leftover individual 4-column chunks ( (nj>>2) & 3 )
#   - scalar xmm tail for nj & 3 columns (the whole row if nj < 4)
# All memory SIMD access uses vmovupd/vmovsd, which accept any alignment;
# arithmetic instructions operate purely on registers (their memory forms
# would require validated alignment that B/C rows cannot guarantee).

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
    # ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9, alpha=xmm0, beta=xmm1
    mov %r8,  %rbx            # rbx = current row of A (will advance by nk*8)
    mov %rcx, %rbp            # rbp = current row of C (will advance by nj*8)
    mov %r9,  %r12            # r12 = B base (constant)
    mov %rdx, %r13            # r13 = nk (k-loop limit)

    mov %rsi, %r14
    shl $3, %r14              # r14 = nj*8 (B/C row stride in bytes)
    mov %r14, %r15
    shr $5, %r15
    and $3, %r15              # r15 = (nj>>2) & 3 : leftover full chunks
    mov %rsi, %r8
    and $3, %r8               # r8  = nj & 3 (scalar tail count; = nj when nj<4)

    mov %r13, %rdx
    shl $3, %rdx              # rdx = nk*8 (A row stride in bytes)
    mov %rdi, %r10            # r10 = ni (row counter)

    # ---- broadcast scalars ----
    vbroadcastsd %xmm0, %ymm13    # alpha  (AVX2 register form)
    vbroadcastsd %xmm1, %ymm14    # beta

# ================= outer loop over rows i of C / A =================
.Lrow:
    # groups of 4 chunks (16 columns) per row: nj>>4 = (nj*8)>>7 = r14>>7
    mov %r14, %r11
    shr $7, %r11              # r11 = number of 16-column groups
    xor %r9, %r9              # r9  = column byte offset within current row
    test %r11, %r11
    jz .Lchunks

# ---------- main loop: groups of 4 chunks (16 columns) ----------
.Lgroup:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    mov %r12, %rsi            # rsi = B[k=0] + column byte offset
    add %r9, %rsi
    xor %rcx, %rcx            # rcx = k
.Lgk:
    vbroadcastsd (%rbx,%rcx,8), %ymm4       # a_ik (m64 form is AVX, 8-byte aligned)
    vmovupd (%rsi), %ymm5                   # B[k][j..j+3]
    vmovupd 32(%rsi), %ymm6                 # B[k][j+4..j+7]
    vmovupd 64(%rsi), %ymm7                 # B[k][j+8..j+11]
    vmovupd 96(%rsi), %ymm8                 # B[k][j+12..j+15]
    vmulpd %ymm5, %ymm4, %ymm9
    vmulpd %ymm6, %ymm4, %ymm10
    vmulpd %ymm7, %ymm4, %ymm11
    vmulpd %ymm8, %ymm4, %ymm12
    vaddpd %ymm9,  %ymm0, %ymm0
    vaddpd %ymm10, %ymm1, %ymm1
    vaddpd %ymm11, %ymm2, %ymm2
    vaddpd %ymm12, %ymm3, %ymm3
    add %r14, %rsi                          # next B row
    inc %rcx
    cmp %r13, %rcx
    jb .Lgk
    # chunk m: alpha*(AB) + beta*C_old
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd (%rbp,%r9), %ymm9
    vmulpd %ymm14, %ymm9, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r9)
    vmulpd %ymm13, %ymm1, %ymm1
    vmovupd 32(%rbp,%r9), %ymm9
    vmulpd %ymm14, %ymm9, %ymm9
    vaddpd %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, 32(%rbp,%r9)
    vmulpd %ymm13, %ymm2, %ymm2
    vmovupd 64(%rbp,%r9), %ymm9
    vmulpd %ymm14, %ymm9, %ymm9
    vaddpd %ymm9, %ymm2, %ymm2
    vmovupd %ymm2, 64(%rbp,%r9)
    vmulpd %ymm13, %ymm3, %ymm3
    vmovupd 96(%rbp,%r9), %ymm9
    vmulpd %ymm14, %ymm9, %ymm9
    vaddpd %ymm9, %ymm3, %ymm3
    vmovupd %ymm3, 96(%rbp,%r9)
    add $128, %r9                           # next group: +16 columns
    dec %r11
    jnz .Lgroup

# ---------- leftover full 4-column chunks ( (nj>>2) & 3 of them) ----------
.Lchunks:
    test %r15, %r15
    jz .Ltail
.Lchunk:
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r12, %rsi
    add %r9, %rsi             # rsi = B[k=0] + column byte offset
    xor %rcx, %rcx
.Lck:
    vbroadcastsd (%rbx,%rcx,8), %ymm4
    vmovupd (%rsi), %ymm5                 # B[k][j..j+3]
    vmulpd %ymm5, %ymm4, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    add %r14, %rsi
    inc %rcx
    cmp %r13, %rcx
    jb .Lck
    vmulpd %ymm13, %ymm0, %ymm0           # alpha * (AB)
    vmovupd (%rbp,%r9), %ymm9             # C_old
    vmulpd %ymm14, %ymm9, %ymm9           # beta * C_old
    vaddpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r9)
    add $32, %r9                          # next chunk: +4 columns
    dec %r15
    jnz .Lchunk

# ---------- scalar tail: nj & 3 columns (entire row when nj < 4) ----------
.Ltail:
    test %r8, %r8
    jz .Lrowend
.Lscl:
    vxorpd %xmm2, %xmm2, %xmm2            # scalar accumulator
    mov %r12, %rsi
    add %r9, %rsi                         # rsi = B[k=0][j]
    xor %rcx, %rcx
.Lsk:
    vmovsd (%rbx,%rcx,8), %xmm3           # a_ik
    vmovsd (%rsi), %xmm5                  # B[k][j] (vmovsd: no alignment req.)
    vmulsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add %r14, %rsi
    inc %rcx
    cmp %r13, %rcx
    jb .Lsk
    vmulsd %xmm13, %xmm2, %xmm2           # alpha * (AB)
    vmovsd (%rbp,%r9), %xmm4              # C_old
    vmulsd %xmm14, %xmm4, %xmm4           # beta * C_old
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
