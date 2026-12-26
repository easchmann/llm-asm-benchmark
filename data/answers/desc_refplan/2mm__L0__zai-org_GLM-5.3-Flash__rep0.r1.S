# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
#                 tmp=r8, A=r9, B,C,D on the stack.
# GNU assembler, AT&T syntax. Uses AVX/AVX2 (no AVX-512).

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # after 6 pushes: ret addr at 48(%rsp), B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)

    mov    56(%rsp), %r10          # r10 = B
    mov    %rcx, %r11              # r11 = nl (saved; rcx is clobbered below)
    vbroadcastsd %xmm1, %ymm3      # ymm3 = beta broadcast (persists)

# ---------------- Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] ---
    mov    %rsi, %rcx
    shl    $3, %rcx                # rcx = 8*nj (row stride of tmp and B)
    mov    %rsi, %r12
    shr    $2, %r12
    shl    $5, %r12                # r12 = (nj & ~3) * 8 = vector-loop byte limit
    mov    %r8,  %r13              # r13 -> tmp row 0
    mov    %r9,  %r14              # r14 -> A   row 0
    vpxor  %ymm5, %ymm5, %ymm5     # ymm5 = 0 (for zeroing tmp rows)
    xor    %ebx, %ebx              # i = 0
.Lp1row:
    cmp    %rdi, %rbx
    jge    .Lp1done

    mov    %r10, %r15              # r15 -> B row 0 (reset for every row i!)
    xor    %eax, %eax              # byte offset in row

    # tmp row := 0
.Lzvec:
    cmp    %r12, %rax
    jae    .Lztail
    vmovups %ymm5, (%r13,%rax)
    add    $32, %rax
    jmp    .Lzvec
.Lztail:
    cmp    %rcx, %rax
    jae    .Lzdone
    vmovsd %xmm5, (%r13,%rax)
    add    $8, %rax
    jmp    .Lztail
.Lzdone:

    xor    %ebp, %ebp              # k = 0
.Lp1k:
    cmp    %rdx, %rbp              # k < nk ?
    jge    .Lp1kend
    vmulsd (%r14,%rbp,8), %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2            # ymm2 = s broadcast
    xor    %eax, %eax              # byte offset in row
.Lp1jvec:
    cmp    %r12, %rax
    jae    .Lp1jtail
    vmulpd (%r15,%rax), %ymm2, %ymm4   # s * B[k][j..j+3]
    vaddpd (%r13,%rax), %ymm4, %ymm4   # += tmp[i][j..j+3]
    vmovups %ymm4, (%r13,%rax)
    add    $32, %rax
    jmp    .Lp1jvec
.Lp1jtail:
    cmp    %rcx, %rax
    jae    .Lp1jend
    vmulsd (%r15,%rax), %xmm2, %xmm4
    vaddsd (%r13,%rax), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax)
    add    $8, %rax
    jmp    .Lp1jtail
.Lp1jend:
    add    %rcx, %r15              # B row k+1
    inc    %rbp
    jmp    .Lp1k
.Lp1kend:
    add    %rcx, %r13              # tmp row i+1
    lea    (%r14,%rdx,8), %r14     # A row i+1 (stride = 8*nk)
    inc    %rbx
    jmp    .Lp1row
.Lp1done:

# ---------------- Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
    mov    72(%rsp), %r12          # r12 = D
    mov    %r11, %rdx
    shl    $3, %rdx                # rdx = 8*nl (row stride of C and D)
    mov    %r11, %r9
    shr    $2, %r9
    shl    $5, %r9                 # r9 = (nl & ~3) * 8 = vector-loop byte limit
    mov    64(%rsp), %r11          # r11 = C (reload; r11 held nl)
    mov    %r8,  %r13              # r13 -> tmp row 0 (stride 8*nj is in rcx)
    mov    %r12, %r14              # r14 -> D row 0
    xor    %ebx, %ebx              # i = 0
.Lp2row:
    cmp    %rdi, %rbx
    jge    .Lp2done

    mov    %r11, %r15              # r15 -> C row 0 (reset for every row i!)
    xor    %eax, %eax              # byte offset in row

    # D row *= beta
.Lsvec:
    cmp    %r9, %rax
    jae    .Lstail
    vmulpd (%r14,%rax), %ymm3, %ymm4
    vmovups %ymm4, (%r14,%rax)
    add    $32, %rax
    jmp    .Lsvec
.Lstail:
    cmp    %rdx, %rax
    jae    .Lsdone
    vmulsd (%r14,%rax), %xmm3, %xmm4   # xmm3 low lane = beta
    vmovsd %xmm4, (%r14,%rax)
    add    $8, %rax
    jmp    .Lstail
.Lsdone:

    xor    %ebp, %ebp              # j = 0
.Lp2j:
    cmp    %rsi, %rbp              # j < nj ?
    jge    .Lp2jend
    vbroadcastsd (%r13,%rbp,8), %ymm2  # ymm2 = tmp[i][j] broadcast
    xor    %eax, %eax              # byte offset in row
.Lp2lvec:
    cmp    %r9, %rax
    jae    .Lp2ltail
    vmulpd (%r15,%rax), %ymm2, %ymm4   # tmp[i][j] * C[j][l..l+3]
    vaddpd (%r14,%rax), %ymm4, %ymm4   # += D[i][l..l+3]
    vmovups %ymm4, (%r14,%rax)
    add    $32, %rax
    jmp    .Lp2lvec
.Lp2ltail:
    cmp    %rdx, %rax
    jae    .Lp2lend
    vmulsd (%r15,%rax), %xmm2, %xmm4
    vaddsd (%r14,%rax), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax)
    add    $8, %rax
    jmp    .Lp2ltail
.Lp2lend:
    add    %rdx, %r15              # C row j+1
    inc    %rbp
    jmp    .Lp2j
.Lp2jend:
    add    %rcx, %r13              # tmp row i+1 (stride 8*nj)
    add    %rdx, %r14              # D   row i+1 (stride 8*nl)
    inc    %rbx
    jmp    .Lp2row
.Lp2done:

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    vzeroupper
    ret
    .size  mm2, . - mm2
