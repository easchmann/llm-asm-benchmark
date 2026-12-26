# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: tmp = alpha * A * B;  D = beta * D + tmp * C
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj, row-major.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Save callee-saved registers (48 bytes)
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments (offsets shifted by 48 for the saved registers):
    # B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)
    mov 56(%rsp), %r10        # B
    mov 64(%rsp), %r11        # C
    mov 72(%rsp), %r12        # D

# ======================= Phase 1: tmp = alpha * A * B =======================
# rbx = i (row counter), r13 = tmp row ptr (+8*nj per row),
# r14 = A row ptr (+8*nk per row, via 8-byte steps in the k loop),
# rbp = k, r15 = B row k ptr (+8*nj per k), rax = j,
# r9 = nj & -4, xmm0 = alpha, ymm2 = broadcast alpha*A[i][k]

    mov %rdi, %rbx            # i = ni
    mov %r8, %r13             # tmp row pointer
    mov %r9, %r14             # A row pointer
    mov %rsi, %r9
    and $-4, %r9              # nj & -4
.Lphase1:
    # --- zero the current tmp row (length nj) ---
    mov %r13, %rax
    vxorps %ymm4, %ymm4, %ymm4
    xor %ebp, %ebp            # j = 0
.Lzv:
    cmp %r9, %rbp             # vector part: j < nj & -4
    jae .Lzt
    vmovups %ymm4, (%rax,%rbp,8)
    add $4, %rbp
    jmp .Lzv
.Lzt:
    mov %r9, %rbp             # j = nj & -4
.Lzs:
    cmp %rsi, %rbp            # scalar tail: j < nj
    jae .Lzd
    vmovsd %xmm4, (%rax,%rbp,8)
    inc %rbp
    jmp .Lzs
.Lzd:
    # --- k loop: tmp[i][*] += alpha*A[i][k] * B[k][*] ---
    mov %rdx, %rbp            # k = nk
    mov %r10, %r15            # B row 0 pointer
.Lkloop:
    vmulsd (%r14), %xmm0, %xmm2     # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # broadcast s
    xor %eax, %eax            # j = 0
.Ljv1:
    cmp %r9, %rax             # vector part: j < nj & -4
    jae .Ljt1
    vmovups (%r15,%rax,8), %ymm4
    vmulps %ymm2, %ymm4, %ymm4
    vaddps (%r13,%rax,8), %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Ljv1
.Ljt1:
    mov %r9, %rax             # j = nj & -4
.Ljs1:
    cmp %rsi, %rax            # scalar tail: j < nj
    jae .Lkd
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r13,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Ljs1
.Lkd:
    lea (%r15,%rsi,8), %r15   # next B row
    add $8, %r14              # next A element (after nk steps -> next row)
    dec %rbp
    jnz .Lkloop
.Lnextrow1:
    lea (%r13,%rsi,8), %r13   # next tmp row
    dec %rbx
    jnz .Lphase1

# ======================= Phase 2: D = beta*D + tmp*C ========================
# rbx = i (row counter), r13 = tmp row ptr (+8 per j),
# r14 = D row ptr (+8*nl per row), rbp = j, r15 = C row j ptr (+8*nl per j),
# rax = l, r9 = nl & -4, xmm1 = beta, ymm3 = broadcast beta,
# ymm2 = broadcast tmp[i][j]

    vbroadcastsd %xmm1, %ymm3 # broadcast beta
    mov %r12, %r14            # D row pointer
    mov %r8, %r13             # tmp row pointer
    mov %rcx, %r9
    and $-4, %r9              # nl & -4
    mov %rdi, %rbx            # i = ni
.Lphase2:
    # --- scale the current D row by beta ---
    mov %r14, %rax
    xor %ebp, %ebp            # l = 0
.Lsv:
    cmp %r9, %rbp             # vector part: l < nl & -4
    jae .Lst
    vmovups (%rax,%rbp,8), %ymm4
    vmulps %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rax,%rbp,8)
    add $4, %rbp
    jmp .Lsv
.Lst:
    mov %r9, %rbp             # l = nl & -4
.Lss:
    cmp %rcx, %rbp            # scalar tail: l < nl
    jae .Lsd
    vmovsd (%rax,%rbp,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rax,%rbp,8)
    inc %rbp
    jmp .Lss
.Lsd:
    # --- j loop: D[i][*] += tmp[i][j] * C[j][*] ---
    mov %rsi, %rbp            # j = nj
    mov %r11, %r15            # C row 0 pointer
.Ljloop:
    vbroadcastsd (%r13), %ymm2      # broadcast tmp[i][j]
    xor %eax, %eax            # l = 0
.Llv:
    cmp %r9, %rax             # vector part: l < nl & -4
    jae .Llt
    vmovups (%r15,%rax,8), %ymm4
    vmulps %ymm2, %ymm4, %ymm4
    vaddps (%r14,%rax,8), %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    add $4, %rax
    jmp .Llv
.Llt:
    mov %r9, %rax             # l = nl & -4
.Lls:
    cmp %rcx, %rax            # scalar tail: l < nl
    jae .Lld
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r14,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc %rax
    jmp .Lls
.Lld:
    lea (%r15,%rcx,8), %r15   # next C row
    add $8, %r13              # next tmp element (after nj steps -> next row)
    dec %rbp
    jnz .Ljloop
.Lnextrow2:
    lea (%r14,%rcx,8), %r14   # next D row
    dec %rbx
    jnz .Lphase2

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
