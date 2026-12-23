# mm2: D = alpha*A*B*C + beta*D  (with tmp = alpha*A*B as intermediate)
# GNU assembler, AT&T syntax, System V x86-64, AVX (256-bit)
    .text
    .globl mm2
mm2:
    # --- save callee-saved registers ---
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack args: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq 56(%rsp), %r10        # r10 = B
    movq 64(%rsp), %r11        # r11 = C
    movq 72(%rsp), %r12        # r12 = D

    # Stash nl (rcx) into A's home area (A pointer already copied to r14 below)
    movq %rcx, 48(%rsp)        # 48(%rsp) = nl

# =================================================================
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# rdi = ni, rsi = nj, rdx = nk, r8 = tmp base, r9 = A base
# =================================================================
    movq %r8,  %r13            # r13 = tmp base (row i of tmp)
    movq %r9,  %r14            # r14 = A base  (row i of A)
    movq %rsi, %r11
    shlq $3, %r11              # r11 = 8*nj   (row stride of tmp and B)
    movq %rdx, %rcx
    shlq $3, %rcx              # rcx = 8*nk   (row stride of A)
    andq $-4, %r9              # r9 = nj & -4 (vector length bound)

.Lrow1:
    # ---- zero current tmp row ----
    vpxor  %xmm4, %xmm4, %xmm4
    xorl   %eax, %eax
.Lzv:
    cmpq  %r9, %rax
    jae   .Lzt
    vmovups %ymm4, (%r13,%rax,8)
    addq  $4, %rax
    jmp   .Lzv
.Lzt:
    cmpq  %rsi, %rax           # j < nj ?
    jae   .Lzdone
    vmovsd %xmm4, (%r13,%rax,8)
    incq  %rax
    jmp   .Lzt
.Lzdone:
    # ---- k loop ----
    movq  %r10, %r15           # r15 = B base (row k of B)
    xorl  %ebp, %ebp
.Lk:
    cmpq  %rdx, %rbp           # k < nk ?
    jae   .Lkdone
    # s = alpha * A[i][k];  broadcast s
    vmulsd (%r14,%rbp,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    # tmp[i][l] += s * B[k][l], vector part (l < nj & -4, step 4)
    xorl  %eax, %eax
.Ljv:
    cmpq  %r9, %rax
    jae   .Ljt
    vmovups (%r13,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    addq  $4, %rax
    jmp   .Ljv
.Ljt:
    # scalar tail
    cmpq  %rsi, %rax
    jae   .Ljdone
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq  %rax
    jmp   .Ljt
.Ljdone:
    addq  %r11, %r15           # next B row
    incq  %rbp
    jmp   .Lk
.Lkdone:
    addq  %r11, %r13           # next tmp row
    addq  %rcx, %r14           # next A row
    subq  $1, %rdi
    jne   .Lrow1

# =================================================================
# Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
# =================================================================
    movq 64(%rsp), %r11        # r11 = C base
    movq 48(%rsp), %rcx        # rcx = nl
    movq %rcx, %r9
    andq $-4, %r9              # r9 = nl & -4
    movq %rcx, %rdx
    shlq $3, %rdx              # rdx = 8*nl (row stride of C and D)
    movq %rsi, %r10
    shlq $3, %r10              # r10 = 8*nj (row stride of tmp)
    vbroadcastsd %xmm1, %ymm3  # ymm3 = beta broadcast
    movq %r8,  %r13            # r13 = tmp base (row i of tmp)
    movq %r12, %r14            # r14 = D base  (row i of D)

.Lrow2:
    # ---- scale current D row by beta ----
    xorl  %eax, %eax
.Lsv:
    cmpq  %r9, %rax
    jae   .Lst
    vmulpd (%r14,%rax,8), %ymm3, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq  $4, %rax
    jmp   .Lsv
.Lst:
    cmpq  %rcx, %rax           # l < nl ?
    jae   .Lsdone
    vmulsd (%r14,%rax,8), %xmm1, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq  %rax
    jmp   .Lst
.Lsdone:
    # ---- j loop ----
    movq  %r11, %r15           # r15 = C base (row j of C)
    xorl  %ebp, %ebp           # j = 0
.Lj2:
    cmpq  %rsi, %rbp           # j < nj ?
    jae   .Lj2done
    # broadcast tmp[i][j]
    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl  %eax, %eax           # l = 0
.Ll:
    cmpq  %r9, %rax
    jae   .Llt
    vmovups (%r14,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq  $4, %rax
    jmp   .Ll
.Llt:
    # scalar tail
    cmpq  %rcx, %rax
    jae   .Lldone
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq  %rax
    jmp   .Llt
.Lldone:
    addq  %rdx, %r15           # next C row
    incq  %rbp
    jmp   .Lj2
.Lj2done:
    addq  %rdx, %r14           # next D row
    addq  %r10, %r13           # next tmp row
    subq  $1, %rdi
    jne   .Lrow2

    # --- restore callee-saved registers and return ---
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
